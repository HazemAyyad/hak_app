import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PagingContent extends QuranContent {
  final loadedPages = <int>{};
  @override
  Future<MushafPageData> page(
    int page,
    QuranRepository repository, {
    bool originalFont = true,
  }) async {
    loadedPages.add(page);
    final verse = repository.verses.firstWhere((verse) => verse.page == page);
    return MushafPageData(page, [
      for (var line = 1; line <= 15; line++)
        MushafWord(
          key: verse.key,
          position: line,
          line: line,
          glyph: verse.text,
          text: verse.text,
        ),
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranRepository repository;
  late AppAppearance appearance;
  late _PagingContent content;
  final pager = find.byKey(const ValueKey('quran-mushaf-pages'));

  setUpAll(() async {
    repository = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    for (final font in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearance = AppAppearance(await SharedPreferences.getInstance());
    content = _PagingContent();
  });

  tearDown(() => appearance.dispose());

  Future<PageController> showPager(
    WidgetTester tester, {
    TextDirection textDirection = TextDirection.rtl,
    QuranPageDirection direction = QuranPageDirection.horizontal,
    int initialPage = 3,
  }) async {
    tester.view.physicalSize = const Size(430, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var page = initialPage;
    await tester.pumpWidget(
      AppearanceScope(
        controller: appearance,
        child: MaterialApp(
          home: Directionality(
            textDirection: textDirection,
            child: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => QuranMushaf(
                  content: content,
                  repository: repository,
                  page: page,
                  selected: null,
                  onPage: (value) => setState(() => page = value),
                  onSelect: (_) {},
                  onOptions: (_) {},
                  paper: Colors.white,
                  ink: Colors.black,
                  fontFamily: 'AmiriQuran',
                  direction: direction,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return tester.widget<PageView>(pager).controller!;
  }

  for (final scenario in [
    (
      name: 'RTL horizontal',
      textDirection: TextDirection.rtl,
      direction: QuranPageDirection.horizontal,
      travel: const Offset(80, 12),
    ),
    (
      name: 'LTR horizontal',
      textDirection: TextDirection.ltr,
      direction: QuranPageDirection.horizontal,
      travel: const Offset(-80, 12),
    ),
    (
      name: 'RTL vertical',
      textDirection: TextDirection.rtl,
      direction: QuranPageDirection.vertical,
      travel: const Offset(12, -80),
    ),
    (
      name: 'LTR vertical',
      textDirection: TextDirection.ltr,
      direction: QuranPageDirection.vertical,
      travel: const Offset(12, -80),
    ),
  ]) {
    testWidgets(
      'coarse diagonal swipe tracks the finger before release: ${scenario.name}',
      (tester) async {
        final controller = await showPager(
          tester,
          textDirection: scenario.textDirection,
          direction: scenario.direction,
        );
        final gesture = await tester.startGesture(tester.getCenter(pager));
        await gesture.moveBy(scenario.travel);
        await tester.pump();
        expect(
          controller.page,
          allOf(greaterThan(2), lessThan(3)),
          reason:
              'A coarse first touch event must move the page while held down',
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  Future<void> shortDrag(
    WidgetTester tester, {
    required bool fast,
    double sign = 1,
  }) async {
    final gesture = await tester.startGesture(tester.getCenter(pager));
    final step = fast ? 20 : 150;
    for (var index = 1; index <= 4; index++) {
      await gesture.moveBy(
        Offset((fast ? 24 : 7) * sign, 0),
        timeStamp: Duration(milliseconds: step * index),
      );
      await tester.pump(Duration(milliseconds: step));
    }
    if (!fast) await tester.pump(const Duration(milliseconds: 250));
    await gesture.up(
      timeStamp: Duration(milliseconds: step * 4 + (fast ? 1 : 250)),
    );
  }

  testWidgets('a short held-down movement starts paging at normal drag slop', (
    tester,
  ) async {
    final controller = await showPager(tester);
    final gesture = await tester.startGesture(tester.getCenter(pager));
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump();
    expect(
      controller.page,
      allOf(greaterThan(2), lessThan(3)),
      reason: 'A page drag must not wait for the larger scale-gesture pan slop',
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a quick short flick turns exactly one page and settles promptly',
    (tester) async {
      final controller = await showPager(tester);
      await shortDrag(tester, fast: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(controller.page, closeTo(3, .001));
      expect(controller.position.isScrollingNotifier.value, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'three sheets on each side stay prepared and only the newcomer loads',
    (tester) async {
      await showPager(tester, initialPage: 100);
      expect(content.loadedPages, {
        for (var page = 97; page <= 103; page++) page,
      });
      for (var page = 97; page <= 103; page++) {
        expect(
          find.byKey(ValueKey('mushaf-viewport-$page'), skipOffstage: false),
          findsOneWidget,
        );
      }
      await shortDrag(tester, fast: true);
      await tester.pumpAndSettle();
      expect(
        content.loadedPages.difference({
          for (var page = 97; page <= 103; page++) page,
        }),
        {104},
      );
      expect(
        find.byKey(const ValueKey('mushaf-viewport-97'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('mushaf-viewport-104'), skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a slow short drag returns to its starting page', (tester) async {
    final controller = await showPager(tester);
    await shortDrag(tester, fast: false);
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(2, .001));
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (
      label: 'RTL horizontal',
      text: TextDirection.rtl,
      direction: QuranPageDirection.horizontal,
      travel: const Offset(390, 0),
    ),
    (
      label: 'LTR horizontal',
      text: TextDirection.ltr,
      direction: QuranPageDirection.horizontal,
      travel: const Offset(-390, 0),
    ),
    (
      label: 'RTL vertical',
      text: TextDirection.rtl,
      direction: QuranPageDirection.vertical,
      travel: const Offset(0, -730),
    ),
    (
      label: 'LTR vertical',
      text: TextDirection.ltr,
      direction: QuranPageDirection.vertical,
      travel: const Offset(0, -730),
    ),
  ]) {
    testWidgets(
      'a fast release near the page edge never overshoots and recoils: ${scenario.label}',
      (tester) async {
        final controller = await showPager(
          tester,
          textDirection: scenario.text,
          direction: scenario.direction,
        );
        await tester.fling(pager, scenario.travel, 7000);
        await tester.pump();
        var previous = controller.page!;
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 8));
          final current = controller.page!;
          expect(current, lessThanOrEqualTo(3.0001));
          expect(current, greaterThanOrEqualTo(previous - .0001));
          previous = current;
        }
        expect(controller.page, closeTo(3, .001));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a deliberate short drag completes after a paused release', (
    tester,
  ) async {
    final controller = await showPager(tester);
    final gesture = await tester.startGesture(tester.getCenter(pager));
    for (var i = 1; i <= 4; i++) {
      await gesture.moveBy(
        const Offset(24, 0),
        timeStamp: Duration(milliseconds: i * 100),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up(timeStamp: const Duration(milliseconds: 710));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(controller.page, closeTo(3, .001));
    expect(controller.position.isScrollingNotifier.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new swipe immediately interrupts a settling page', (
    tester,
  ) async {
    final controller = await showPager(tester);
    await shortDrag(tester, fast: true);
    await tester.pump(const Duration(milliseconds: 16));
    final settlingPage = controller.page!;
    expect(settlingPage, allOf(greaterThan(2), lessThan(3)));

    final reverse = await tester.startGesture(tester.getCenter(pager));
    await reverse.moveBy(const Offset(-80, 12));
    await tester.pump();
    expect(
      controller.page,
      lessThan(settlingPage),
      reason: 'The second swipe must take control before the first has settled',
    );
    await reverse.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'consecutive flicks keep the visible sheet ready without waiting for idle',
    (tester) async {
      final controller = await showPager(tester, initialPage: 10);
      for (var i = 0; i < 8; i++) {
        await shortDrag(tester, fast: true);
        await tester.pump(const Duration(milliseconds: 16));
        final visiblePage = controller.page!.round() + 1;
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is MushafCanvas && widget.data.page == visiblePage,
            skipOffstage: false,
          ),
          findsOneWidget,
          reason: 'A second flick must not leave the visible sheet deferred',
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(controller.page, greaterThan(9));
    },
  );

  testWidgets('a slow substantial drag commits to the neighboring page', (
    tester,
  ) async {
    final controller = await showPager(tester);
    final gesture = await tester.startGesture(tester.getCenter(pager));
    for (var index = 1; index <= 8; index++) {
      await gesture.moveBy(
        const Offset(35, 0),
        timeStamp: Duration(milliseconds: index * 150),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up(timeStamp: const Duration(milliseconds: 1450));
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(3, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'canceling a partial swipe restores the page and next swipe works',
    (tester) async {
      final controller = await showPager(tester);
      final gesture = await tester.startGesture(tester.getCenter(pager));
      await gesture.moveBy(const Offset(96, 12));
      await tester.pump();
      expect(controller.page, allOf(greaterThan(2), lessThan(3)));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(controller.page, closeTo(2, .001));
      expect(tester.takeException(), isNull);

      final next = await tester.startGesture(tester.getCenter(pager));
      await next.moveBy(const Offset(80, 12));
      await tester.pump();
      expect(controller.page, allOf(greaterThan(2), lessThan(3)));
      await next.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('removing the pager during a drag leaves no disposed position', (
    tester,
  ) async {
    final controller = await showPager(tester);
    final gesture = await tester.startGesture(tester.getCenter(pager));
    await gesture.moveBy(const Offset(96, 12));
    await tester.pump();
    expect(controller.page, allOf(greaterThan(2), lessThan(3)));

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final boundary in [(page: 1, sign: -1.0), (page: 604, sign: 1.0)]) {
    testWidgets('swiping outward keeps boundary page ${boundary.page}', (
      tester,
    ) async {
      final controller = await showPager(tester, initialPage: boundary.page);
      await shortDrag(tester, fast: true, sign: boundary.sign);
      await tester.pumpAndSettle();
      expect(controller.page, closeTo(boundary.page - 1, .001));
      expect(tester.takeException(), isNull);
    });
  }

  for (final startWithDrag in [false, true]) {
    testWidgets(
      'pinch returning to normal scale cannot become a page swipe${startWithDrag ? ' after an initial drag' : ''}',
      (tester) async {
        final controller = await showPager(tester);
        final viewer = find.descendant(
          of: find.byKey(const ValueKey('mushaf-viewport-3')),
          matching: find.byType(InteractiveViewer),
        );
        final focus = tester.getCenter(viewer);
        final first = await tester.startGesture(
          focus - const Offset(40, 0),
          pointer: 1,
        );
        if (startWithDrag) {
          await first.moveBy(const Offset(60, 0));
          await tester.pump();
        }
        final second = await tester.startGesture(
          focus + const Offset(60, 0),
          pointer: 2,
        );
        await first.moveTo(focus - const Offset(100, 0));
        await second.moveTo(focus + const Offset(100, 0));
        await tester.pump();
        final transform = tester
            .widget<InteractiveViewer>(viewer)
            .transformationController!;
        expect(transform.value.getMaxScaleOnAxis(), greaterThan(1));
        expect(controller.page, closeTo(2, .001));

        await first.moveTo(focus - const Offset(10, 0));
        await second.moveTo(focus + const Offset(10, 0));
        await tester.pump();
        expect(transform.value.getMaxScaleOnAxis(), closeTo(1, .001));
        await second.up();
        await first.moveBy(const Offset(120, 0));
        await tester.pump();
        expect(controller.page, closeTo(2, .001));
        await first.up();
        await tester.pumpAndSettle();
        expect(controller.page, closeTo(2, .001));

        final next = await tester.startGesture(tester.getCenter(pager));
        await next.moveBy(const Offset(80, 12));
        await tester.pump();
        expect(controller.page, allOf(greaterThan(2), lessThan(3)));
        await next.up();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
