import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/navigation/more_page.dart';

void main() {
  testWidgets(
    'header image spans the screen and its title aligns with content',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: Column(
                children: [
                  const DirectoryHeader(
                    title: 'المسبحة',
                    subtitle: 'ذكر يدوم معك',
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      key: const ValueKey('content'),
                      height: 100,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final image = tester.getRect(find.byType(Image));
      final content = tester.getRect(find.byKey(const ValueKey('content')));
      expect(image.left, 0);
      expect(image.right, 390);
      expect(tester.getRect(find.text('المسبحة')).right, content.right);
      expect(image.height, lessThanOrEqualTo(140));
      expect(tester.takeException(), isNull);
    },
  );

  for (final direction in TextDirection.values) {
    testWidgets('header fits its parent with large text in ${direction.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(800, 1000),
                textScaler: TextScaler.linear(2),
              ),
              child: Directionality(
                textDirection: direction,
                child: SizedBox(
                  width: 320,
                  child: SingleChildScrollView(
                    child: DirectoryHeader(
                      title: direction == TextDirection.rtl
                          ? 'مواقيت الصلاة'
                          : 'Nearby mosques',
                      subtitle: direction == TextDirection.rtl
                          ? 'مواقيتك حسب الموقع والطريقة المختارة'
                          : 'Mosques around your selected location',
                      onBack: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(Image)).right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    });
  }
}
