import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/core/localization/time_picker_12h.dart';
import 'package:haq_app/features/settings/data/app_settings.dart';

void main() {
  test(
    '12 hour labels distinguish midnight noon and evening without changing minutes',
    () {
      expect(AppSettings.clockLabel(0), '12:00 صباحًا');
      expect(AppSettings.clockLabel(720), '12:00 مساءً');
      expect(AppSettings.clockLabel(1439), '11:59 مساءً');
    },
  );
  for (final code in ['ar', 'en', 'tr']) {
    testWidgets('time selection stays 12 hour on a 24 hour device in $code', (
      tester,
    ) async {
      TimeOfDay? selected;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(code),
          supportedLocales: const [Locale('ar'), Locale('en'), Locale('tr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () async {
                  selected = await showTimePicker12h(
                    context: context,
                    initialTime: const TimeOfDay(hour: 13, minute: 7),
                  );
                },
                child: const Text('choose'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('choose'));
      await tester.pumpAndSettle();
      final standard = find.byType(TimePickerDialog);
      final dialog = standard.evaluate().isNotEmpty
          ? standard
          : find.byType(AlertDialog);
      final context = tester.element(dialog);
      if (standard.evaluate().isNotEmpty) {
        expect(MediaQuery.of(context).alwaysUse24HourFormat, false);
      } else {
        expect(
          tester
              .widget<DropdownButtonFormField<int>>(
                find.byKey(const ValueKey('time-12-hour')),
              )
              .initialValue,
          1,
        );
        expect(
          tester
              .widget<DropdownButtonFormField<DayPeriod>>(
                find.byKey(const ValueKey('time-12-period')),
              )
              .initialValue,
          DayPeriod.pm,
        );
      }
      await tester.tap(
        find.text(MaterialLocalizations.of(context).okButtonLabel),
      );
      await tester.pumpAndSettle();
      expect(selected, const TimeOfDay(hour: 13, minute: 7));
      await tester.pumpWidget(const SizedBox());
    });
  }
}
