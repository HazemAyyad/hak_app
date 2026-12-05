import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/core/presentation/section_guide.dart';
import 'package:haq_app/core/presentation/reading_duration_badge.dart';
import 'package:haq_app/features/religious_content/data/sahih_hadith_repository.dart';
import 'package:haq_app/features/religious_activity/data/activity_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingBundle extends CachingAssetBundle {
  final requested = <String>[];
  @override
  Future<ByteData> load(String key) {
    requested.add(key);
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'first introduction remains unseen after cancel and is remembered only after continuing',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var opened = 0;
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.35)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  if (await ensureSectionGuide(
                    context,
                    prefs,
                    'khatma',
                    'الختمة',
                  )) {
                    opened++;
                  }
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(SectionGuidePage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(opened, 0);
      expect(prefs.getBool('section.guide.v1.khatma'), isNot(true));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('عن القسم'), findsOneWidget);
      expect(find.textContaining('قسّم قراءة القرآن'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('section-guide-next')));
      await tester.pumpAndSettle();
      expect(find.text('طريقة الاستخدام'), findsOneWidget);
      await tester.tap(find.text('السابق'));
      await tester.pumpAndSettle();
      expect(find.text('عن القسم'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('section-guide-pages')),
        const Offset(-270, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('section-guide-continue')));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(prefs.getBool('section.guide.v1.khatma'), true);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(opened, 2);
      expect(find.byType(SectionGuidePage), findsNothing);
    },
  );

  testWidgets('reading duration pauses while another route covers the reader', (
    tester,
  ) async {
    final navigation = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigation,
        home: const Scaffold(body: ReadingDurationBadge()),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    final before = tester
        .widget<Text>(find.byKey(const ValueKey('reading-duration')))
        .data!;
    expect(before, isNot('0:00'));
    unawaited(
      navigation.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Covered')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    final offstage = find.byKey(
      const ValueKey('reading-duration'),
      skipOffstage: false,
    );
    final paused = tester.widget<Text>(offstage).data;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Text>(offstage).data, paused);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'hadith index preserves the publisher and text loads in independent twenty-item batches',
    () async {
      final assets = _CountingBundle();
      final source = SahihHadithRepository(assets: assets);
      final index = await source.index();
      final rows = index['items'] as List;
      expect(index['source_metadata'], contains('https://hadeethenc.com/ar'));
      expect(index['total'], rows.length);
      expect(rows.length, greaterThan(1000));
      expect(rows.map((r) => r['id']).toSet().length, rows.length);
      final first = await source.item(rows.first['id'] as String);
      expect(first.text, isNotEmpty);
      expect(RegExp('البخاري|مسلم').hasMatch(first.source), true);
      expect(assets.requested.where((p) => !p.endsWith('index.json')), [
        'assets/religious/sahih/1.json',
      ]);
      await source.item(rows[19]['id'] as String);
      expect(assets.requested.length, 2);
      await source.item(rows[20]['id'] as String);
      expect(assets.requested.last, 'assets/religious/sahih/2.json');
      for (final row in rows) {
        expect(RegExp('البخاري|مسلم').hasMatch(row['source'] as String), true);
      }
      final raw =
          jsonDecode(File('assets/religious/sahih/1.json').readAsStringSync())
              as Map;
      expect(first.text, (raw['items'] as List).first['text']);
    },
  );

  test(
    'optional remembrance virtue roundtrips while old records retain their shape',
    () {
      final legacy = PersonalDhikr(
        id: '00000000-0000-4000-8000-000000000001',
        text: 'ذكر',
        target: 3,
      );
      expect(legacy.toJson().containsKey('benefit'), false);
      final modern = PersonalDhikr.fromJson({
        ...legacy.toJson(),
        'benefit': 'فضل كتبه المستخدم',
      });
      expect(
        PersonalDhikr.fromJson(modern.toJson()).benefit,
        'فضل كتبه المستخدم',
      );
      expect(legacy.toJson()['target'], 3);
    },
  );
}
