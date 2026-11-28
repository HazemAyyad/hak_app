import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/admin/data/managed_app_content.dart';
import 'package:haq_app/features/articles/data/home_article.dart';
import 'package:haq_app/features/articles/presentation/home_articles_page.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:haq_app/main.dart' show ArticlesRow;
import 'package:shared_preferences/shared_preferences.dart';

class ArticleCloud implements HttpClientAdapter {
  ArticleCloud(this.document);
  Map<String, dynamic> document;
  bool offline = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    final payload = jsonEncode(document);
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'schema': 1,
          'payload': payload,
          'bytes': utf8.encode(payload).length,
          'sha256': sha256.convert(utf8.encode(payload)).toString(),
        },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Map<String, dynamic>> demos;
  late QuranRepository repository;
  late ReligiousCatalog catalog;
  setUpAll(() {
    demos = List<Map<String, dynamic>>.from(
      jsonDecode(File('assets/home/articles.json').readAsStringSync()) as List,
    );
    repository = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    catalog = ReligiousCatalog.fromJson(
      jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  });

  Map<String, dynamic> snapshot(List<Map<String, dynamic>> articles) => {
    'schema_version': 1,
    'articles': articles,
    'audio': [],
    'daily': [],
    'adhkar': jsonDecode(
      File('assets/religious/adhkar.json').readAsStringSync(),
    ),
    'sakinah': [
      for (final id in ['calm', 'peace', 'gratitude', 'repentance', 'trust'])
        {
          'id': id,
          'name': 'مسار',
          'tagline': 'وصف',
          'dhikr': <String>[],
          'verses': ['2:201'],
          'closing_dua': 'دعاء',
          'closing_source': 'مصدر',
        },
    ],
  };

  test(
    'articles preserve editorial order, reject unsafe links and never show hidden records',
    () {
      expect(HomeArticle.parse(demos).length, 6);
      final rows = [
        {...demos[1]},
        {...demos[0], 'published': false},
      ];
      expect(HomeArticle.parse(rows).single.id, demos[1]['id']);
      for (final invalid in [
        {...demos[0], 'image_url': 'http://example.test/image.png'},
        {...demos[0], 'source_url': 'https://user:secret@example.test/'},
        {...demos[0], 'body': ''},
      ]) {
        expect(() => HomeArticle.parse([invalid]), throwsFormatException);
      }
      expect(
        () => HomeArticle.parse([demos[0], demos[0]]),
        throwsFormatException,
      );
      final old = snapshot([])..remove('articles');
      expect(
        ManagedAppContent.parse(jsonEncode(old), repository).articles,
        isEmpty,
      );
    },
  );

  test(
    'published server edits persist offline and hiding all articles never restores demo data',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final quran = QuranController(
        initialRepository: repository,
        preferences: prefs,
      );
      await quran.load();
      final cloud = ArticleCloud(
        snapshot([
          {...demos[0], 'title': 'عنوان منشور من الإدارة'},
        ]),
      );
      final controller = ReligiousController(
        quran: quran,
        initialCatalog: catalog,
        dio: Dio()..httpClientAdapter = cloud,
      );
      addTearDown(() {
        controller.dispose();
        quran.dispose();
      });
      await controller.load();
      expect(controller.articles.length, 6);
      await controller.refreshManagedContent(force: true);
      expect(controller.articles.single.title, 'عنوان منشور من الإدارة');
      cloud.offline = true;
      await controller.refreshManagedContent(force: true);
      expect(controller.articles.single.title, 'عنوان منشور من الإدارة');
      final restored = ReligiousController(
        quran: quran,
        initialCatalog: catalog,
      );
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.articles.single.title, 'عنوان منشور من الإدارة');
      cloud.offline = false;
      cloud.document = snapshot([]);
      await controller.refreshManagedContent(force: true);
      expect(controller.articles, isEmpty);
      expect(
        ManagedAppContent.parse(
          prefs.getString('haq.managed-content.v1')!,
          repository,
        ).articles,
        isEmpty,
      );
      final emptyRestart = ReligiousController(
        quran: quran,
        initialCatalog: catalog,
      );
      addTearDown(emptyRestart.dispose);
      await emptyRestart.load();
      expect(emptyRestart.articles, isEmpty);
    },
  );

  testWidgets(
    'home cards open real article bodies and all articles can be searched at enlarged text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final quran = QuranController();
      final controller = ReligiousController(quran: quran);
      controller.managedContent = ManagedAppContent.parse(
        jsonEncode(snapshot(demos)),
        repository,
      );
      addTearDown(() {
        controller.dispose();
        quran.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  ArticlesRow(
                    articles: controller.articles,
                    onOpen: (article) => openHomeArticle(context, article),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            HomeArticlesPage(controller: controller),
                      ),
                    ),
                    child: const Text('عرض الكل'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(demos[0]['title'] as String), findsOneWidget);
      await tester.tap(find.text(demos[0]['title'] as String));
      await tester.pumpAndSettle();
      expect(find.byType(HomeArticlePage), findsOneWidget);
      expect(
        find.text((demos[0]['body'] as String).split('\n\n').first),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('عرض الكل'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'التطوع');
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('article-${demos.last['id']}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('article-${demos.first['id']}')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
