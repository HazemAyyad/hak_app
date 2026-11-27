import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/account/presentation/social_username_dialog.dart';

void main() {
  for (final provider in ['Google', 'Facebook']) {
    for (final submit in [true, false]) {
      testWidgets(
        '$provider closes a focused username dialog safely ($submit)',
        (tester) async {
          Future<String?>? result;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () {
                      result = showDialog<String>(
                        context: context,
                        builder: (_) => SocialUsernameDialog(title: provider),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'haqtest20261128');
          await tester.tap(find.text(submit ? 'متابعة' : 'إلغاء'));
          // The result arrives before the route finishes removing the field.
          await tester.pump();
          expect(await result, submit ? 'haqtest20261128' : null);
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
          expect(find.byType(TextField), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
