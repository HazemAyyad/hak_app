import 'package:flutter/material.dart';

/// A clock time always uses 1–12 and an explicit day period, regardless of the
/// phone's 24-hour preference. Stored TimeOfDay values remain unchanged.
Future<TimeOfDay?> showTimePicker12h({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
  bool useRootNavigator = true,
}) {
  final labels = MaterialLocalizations.of(context);
  final format = labels.timeOfDayFormat(alwaysUse24HourFormat: false);
  if (hourFormat(of: format) == HourFormat.h) {
    return showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: helpText,
      useRootNavigator: useRootNavigator,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: child!,
      ),
    );
  }
  // Some locales default to a 24-hour dial even when the device override is off.
  var hour = initialTime.hourOfPeriod == 0 ? 12 : initialTime.hourOfPeriod;
  var minute = initialTime.minute;
  var period = initialTime.period;
  return showDialog<TimeOfDay>(
    context: context,
    useRootNavigator: useRootNavigator,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(helpText ?? labels.timePickerDialHelpText),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 100,
                child: DropdownButtonFormField<int>(
                  key: const ValueKey('time-12-hour'),
                  initialValue: hour,
                  decoration: InputDecoration(
                    labelText: labels.timePickerHourLabel,
                  ),
                  items: [
                    for (var h = 1; h <= 12; h++)
                      DropdownMenuItem(value: h, child: Text('$h')),
                  ],
                  onChanged: (v) => update(() => hour = v!),
                ),
              ),
              SizedBox(
                width: 100,
                child: DropdownButtonFormField<int>(
                  key: const ValueKey('time-12-minute'),
                  initialValue: minute,
                  decoration: InputDecoration(
                    labelText: labels.timePickerMinuteLabel,
                  ),
                  items: [
                    for (var m = 0; m < 60; m++)
                      DropdownMenuItem(
                        value: m,
                        child: Text(m.toString().padLeft(2, '0')),
                      ),
                  ],
                  onChanged: (v) => update(() => minute = v!),
                ),
              ),
              DropdownButtonFormField<DayPeriod>(
                key: const ValueKey('time-12-period'),
                initialValue: period,
                items: [
                  DropdownMenuItem(
                    value: DayPeriod.am,
                    child: Text(labels.anteMeridiemAbbreviation),
                  ),
                  DropdownMenuItem(
                    value: DayPeriod.pm,
                    child: Text(labels.postMeridiemAbbreviation),
                  ),
                ],
                onChanged: (v) => update(() => period = v!),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(labels.cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              TimeOfDay(
                hour: hour % 12 + (period == DayPeriod.pm ? 12 : 0),
                minute: minute,
              ),
            ),
            child: Text(labels.okButtonLabel),
          ),
        ],
      ),
    ),
  );
}
