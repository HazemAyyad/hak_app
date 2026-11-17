import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_refresh.dart';

void main() {
  testWidgets(
    'short pages refresh once, use their own data source, and retain a single indicator',
    (tester) async {
      var general = 0, local = 0;
      final finished = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: AppRefreshHost(
            onRefresh: () async {
              general++;
            },
            child: Scaffold(
              body: AppRefreshRegion(
                onRefresh: () {
                  local++;
                  return finished.future;
                },
                child: ListView(children: const [Text('Short page')]),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(RefreshIndicator), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(local, 1);
      expect(general, 0);
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pump();
      expect(local, 1);
      finished.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ordinary pages use the shared refresh; horizontal readers do not trigger it',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AppRefreshHost(
            onRefresh: () async {
              calls++;
            },
            child: Scaffold(body: ListView(children: const [Text('Settings')])),
          ),
        ),
      );
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.pumpWidget(
        MaterialApp(
          home: AppRefreshHost(
            onRefresh: () async {
              calls++;
            },
            child: Scaffold(
              body: PageView(
                children: const [Text('Page one'), Text('Page two')],
              ),
            ),
          ),
        ),
      );
      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a swipe over selectable text scrolls the page', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppRefreshHost(onRefresh: () async {}, child: child!),
        home: Scaffold(
          body: ListView(
            controller: page,
            children: const [
              SelectableText('Original text'),
              SelectableText.rich(TextSpan(text: 'Translated text')),
              SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );

    for (final text in ['Original text', 'Translated text']) {
      final target = find.text(text);
      await tester.drag(target, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(page.offset, greaterThan(0), reason: text);
      page.jumpTo(0);
      await tester.pumpAndSettle();
    }

    await tester.longPressAt(
      tester.getTopLeft(find.text('Original text')) + const Offset(24, 8),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
  });

  testWidgets('multiline fields scroll when their text overflows', (
    tester,
  ) async {
    final page = ScrollController();
    final content = TextEditingController(
      text: List.generate(16, (index) => 'Line $index').join('\n'),
    );
    addTearDown(page.dispose);
    addTearDown(content.dispose);
    const shortField = ValueKey('short-field');
    const longField = ValueKey('long-field');
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppRefreshHost(onRefresh: () async {}, child: child!),
        home: Scaffold(
          body: ListView(
            controller: page,
            children: [
              const TextField(key: shortField, maxLines: 3),
              TextField(key: longField, controller: content, maxLines: 3),
              const SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );

    await tester.drag(find.byKey(shortField), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(page.offset, greaterThan(0));
    page.jumpTo(0);
    await tester.pumpAndSettle();

    final field = find.byKey(longField);
    final scrollable = find.descendant(
      of: field,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    final before = position.pixels;
    await tester.drag(field, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(before));
    expect(page.offset, 0);
  });
}
