import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/quran/presentation/quran_prepared_surface.dart';

void main() {
  testWidgets('prepared pixels retain real taps, semantics and invalidation', (
    tester,
  ) async {
    final pages = PageController();
    final queue = QuranSheetRasterQueue(pages);
    var taps = 0;
    var revision = 0;
    var enabled = true;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return PageView(
                controller: pages,
                children: [
                  QuranPreparedSurface(
                    queue: queue,
                    page: 1,
                    enabled: enabled,
                    child: ColoredBox(
                      color: revision == 0 ? Colors.white : Colors.yellow,
                      child: Center(
                        child: TextButton(
                          onPressed: () => taps++,
                          child: Text('Verse $revision'),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    Future<void> awaitPixels() async {
      for (var i = 0; i < 20 && find.byType(RawImage).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byType(RawImage), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await awaitPixels();
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Verse 0'), findsOneWidget);
    await tester.tap(find.text('Verse 0'));
    expect(taps, 1);
    final oldImage = tester.widget<RawImage>(find.byType(RawImage)).image;
    update(() => revision++);
    await tester.pump();
    await awaitPixels();
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).image,
      isNot(same(oldImage)),
    );
    await tester.tap(find.text('Verse 1'));
    expect(taps, 2);
    update(() => enabled = false);
    await tester.pump();
    expect(find.byType(RawImage), findsNothing);
    await tester.tap(find.text('Verse 1'));
    expect(taps, 3);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    queue.dispose();
    pages.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('offscreen prepared sheets contain their own actual pixels', (
    tester,
  ) async {
    final pages = PageController(initialPage: 1);
    final queue = QuranSheetRasterQueue(pages);
    const colors = [Colors.red, Colors.green, Colors.blue];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PageView(
            controller: pages,
            allowImplicitScrolling: true,
            scrollCacheExtent: const ScrollCacheExtent.viewport(1),
            children: [
              for (var i = 0; i < 3; i++)
                QuranPreparedSurface(
                  key: ValueKey('surface-$i'),
                  queue: queue,
                  page: i + 1,
                  enabled: true,
                  child: ColoredBox(color: colors[i]),
                ),
            ],
          ),
        ),
      ),
    );
    for (
      var attempt = 0;
      attempt < 40 &&
          find.byType(RawImage, skipOffstage: false).evaluate().length < 3;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    for (var i = 0; i < 3; i++) {
      final finder = find.descendant(
        of: find.byKey(ValueKey('surface-$i'), skipOffstage: false),
        matching: find.byType(RawImage, skipOffstage: false),
        skipOffstage: false,
      );
      expect(finder, findsOneWidget);
      final image = tester.widget<RawImage>(finder).image!;
      final bytes = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      final rgba = bytes!.buffer.asUint8List();
      final color = colors[i].toARGB32();
      expect(rgba.take(4).toList(), [
        (color >> 16) & 255,
        (color >> 8) & 255,
        color & 255,
        255,
      ]);
    }
    await tester.pumpWidget(const SizedBox());
    queue.dispose();
    pages.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
