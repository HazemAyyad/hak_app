import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/account/data/app_session.dart';
import 'package:haq_app/features/admin/data/managed_app_content.dart';
import 'package:haq_app/features/admin/data/managed_audio.dart';
import 'package:haq_app/features/admin/presentation/admin_workspace_page.dart';
import 'package:haq_app/features/admin/presentation/admin_audio_import_page.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/settings/data/dhikr_recitation_catalog.dart';

class WorkspaceSession extends ChangeNotifier implements AppSession {
  WorkspaceSession([Set<String>? grants])
    : permissions =
          grants ??
          {
            'admin.enter',
            'publications.manage',
            'publications.publish',
            'library.manage',
            'catalogs.manage',
            'community.manage',
            'community.moderate',
            'services.manage',
            'accounts.manage',
            'team.manage',
            'review',
            'publish',
          };
  @override
  final Set<String> permissions;
  @override
  bool get admin => true;
  @override
  Map<String, dynamic>? profile = {'id': 1};
  @override
  bool can(String permission) => permissions.contains(permission);
  final calls = <(String, String, Object?)>[];
  Map<String, dynamic> metadata = {
    'fields': [
      {'key': 'title', 'label': 'العنوان', 'type': 'text'},
      {'key': 'published', 'label': 'إظهار للمستخدمين', 'type': 'bool'},
    ],
    'items': <Map<String, dynamic>>[],
    'can_create': true,
    'managed': false,
    'revision': 0,
    'version': 'v1',
  };
  @override
  Future<Map<String, dynamic>> adminRequest(
    String method,
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    calls.add((method, path, data));
    if (path == 'workspace/audio/media') {
      return {
        'url': 'https://example.test/storage/recording.mp3',
        'file_url': 'https://example.test/storage/recording.mp3',
        'batch_token': 'test-batch',
      };
    }
    return method == 'GET' ? metadata : {'saved': true};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'published Quran ordering filters selections without removing cached source identities',
    () async {
      final catalog = await QuranAudioCatalog.load();
      final local = catalog.approvedRecitations.map((r) => r.id).toList();
      expect(local, contains('mp3quran:118'));
      addTearDown(() => ManagedAudioRegistry.quranReaderOrder = null);
      ManagedAudioRegistry.quranReaderOrder = [local[2], local[1], local.last];
      expect(catalog.approvedRecitations.map((r) => r.id), [
        local[2],
        local[1],
        local.last,
      ]);
      expect(catalog.recitations.map((r) => r.id), contains(local.first));
    },
  );
  final capture = GlobalKey();
  Future<void> host(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          fontFamily: 'Cairo',
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF08675F),
            brightness: brightness,
          ),
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: RepaintBoundary(key: capture, child: child),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUpAll(() async {
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    final icon = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icon.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icon.readAsBytesSync())),
          ))
          .load();
    }
  });
  tearDown(() {
    ManagedAudioRegistry.entries = const [];
    ManagedReferenceRegistry.tafsirs = const [];
  });

  testWidgets(
    'home presents native sections and restricts actions to the granted role',
    (tester) async {
      final session = WorkspaceSession({'admin.enter', 'publications.manage'});
      await host(tester, AdminWorkspacePage(session: session));
      expect(find.text('رسالة جديدة'), findsOneWidget);
      expect(find.text('قصة جديدة'), findsNothing);
      expect(find.text('حلقات الذكر'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('admin-space-application')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-module-quran')), findsNothing);
      expect(
        find.byKey(const ValueKey('admin-module-languages')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('admin-space-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('رسالة جديدة'));
      await tester.pumpAndSettle();
      expect(session.calls.first.$2, startsWith('workspace/messages?'));
      expect(find.textContaining('إضافة: رسائل حق'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'all existing workspace sections remain reachable through search',
    (tester) async {
      final session = WorkspaceSession();
      await host(tester, AdminWorkspacePage(session: session));
      await tester.tap(find.byTooltip('البحث في الإدارة'));
      await tester.pumpAndSettle();
      for (final entry in workspaceSections.entries) {
        await tester.enterText(find.byType(TextField), entry.value.$1);
        await tester.pumpAndSettle();
        final link = find.byKey(ValueKey('admin-link-${entry.key}'));
        await tester.scrollUntilVisible(
          link,
          180,
          scrollable: find
              .descendant(
                of: find.byType(ListView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(session.calls.last.$1, 'GET');
        expect(session.calls.last.$2, startsWith('workspace/${entry.key}?'));
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: entry.key);
      }
      expect(session.calls.length, workspaceSections.length);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'workspace search opens the existing library API without changing records',
    (tester) async {
      final session = WorkspaceSession();
      await host(tester, AdminWorkspacePage(session: session));
      await tester.tap(find.byTooltip('البحث في الإدارة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'اذكار المسلم');
      expect(find.byType(TextField), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('أذكار المسلم'), findsOneWidget);
      expect(find.text('حلقات الذكر'), findsNothing);
      await tester.tap(find.text('أذكار المسلم'));
      await tester.pumpAndSettle();
      expect(session.calls.single.$1, 'GET');
      expect(session.calls.single.$2, startsWith('workspace/adhkar-items?'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'restricted language editors retain sources without global workspace access',
    (tester) async {
      final session = WorkspaceSession()..permissions.add('languages.manage');
      session.profile = {
        'id': 1,
        'locales': ['en'],
      };
      await host(tester, AdminWorkspacePage(session: session));
      expect(find.text('رسالة جديدة'), findsNothing);
      expect(
        find.byKey(const ValueKey('admin-module-community')),
        findsNothing,
      );
      await tester.tap(find.byTooltip('البحث في الإدارة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'مصادر القرآن');
      await tester.pumpAndSettle();
      expect(
        find.text('اللغات والترجمات ومصادر القرآن والأحاديث'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'أذكار المسلم');
      await tester.pumpAndSettle();
      expect(find.text('ما في أقسام مطابقة للبحث'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'الإعدادات العامة');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-link-settings')), findsNothing);
      expect(session.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'revoking permissions removes the selected area and its shortcuts',
    (tester) async {
      final session = WorkspaceSession();
      await host(tester, AdminWorkspacePage(session: session));
      await tester.tap(find.byKey(const ValueKey('admin-space-application')));
      await tester.pumpAndSettle();
      final community = find.byKey(const ValueKey('admin-module-community'));
      await tester.scrollUntilVisible(
        community,
        180,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(community);
      await tester.pumpAndSettle();
      expect(find.text('حلقات الذكر'), findsOneWidget);
      session.permissions.removeAll({'community.manage', 'community.moderate'});
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('admin-module-community')),
        findsNothing,
      );
      expect(find.text('حلقات الذكر'), findsNothing);
      expect(find.text('مساحة التطبيق'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('admin-space-association')),
        findsNothing,
      );
      expect(find.text('قيد التجهيز'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'catalog reviewers can browse managed content with no creation shortcuts',
    (tester) async {
      final session = WorkspaceSession({'admin.enter', 'catalogs.review'});
      await host(tester, AdminWorkspacePage(session: session));
      expect(find.text('رسالة جديدة'), findsNothing);
      await tester.tap(find.byTooltip('البحث في الإدارة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'سكينة');
      await tester.pumpAndSettle();
      expect(find.text('محتوى سكينة'), findsOneWidget);
      await tester.tap(find.text('محتوى سكينة'));
      await tester.pumpAndSettle();
      expect(session.calls.single.$2, startsWith('workspace/sakinah?'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'editor submits the record and original revision, and leaves after save',
    (tester) async {
      final session = WorkspaceSession();
      await host(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => AdminWorkspaceEditor(
                    session: session,
                    section: 'daily',
                    record: {'id': 'test', 'title': 'Old'},
                    metadata: session.metadata,
                  ),
                ),
              ),
              child: const Text('فتح'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'عنوان جديد');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      final call = session.calls.single;
      expect(call.$1, 'POST');
      expect(call.$2, 'workspace/daily');
      final payload = call.$3 as Map;
      expect(payload['revision'], 0);
      expect((payload['record'] as Map)['title'], 'عنوان جديد');
      expect(find.text('فتح'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'publication confirmation is a real preview and cancelling does not write',
    (tester) async {
      final session = WorkspaceSession();
      session.metadata = {
        ...session.metadata,
        'fields': [
          {'key': 'title', 'label': 'العنوان', 'type': 'text'},
          {
            'key': 'content_id',
            'label': 'المادة',
            'type': 'select',
            'options': [
              {
                'value': 'sample',
                'label': 'مادة اختبار',
                'text': 'نص مصدر توضيحي',
                'source': 'مصدر اختبار',
              },
            ],
          },
        ],
      };
      await host(
        tester,
        AdminWorkspaceEditor(
          session: session,
          section: 'messages',
          record: {
            'title': 'رسالة اختبار',
            'kind': 'dua',
            'content_id': 'sample',
            'status': 'draft',
          },
          metadata: session.metadata,
        ),
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('نص مصدر توضيحي'), findsOneWidget);
      await tester.tap(find.text('رجوع للتعديل'));
      await tester.pumpAndSettle();
      expect(session.calls, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'admin screens fit small screens and enlarged text in light and dark themes',
    (tester) async {
      for (final brightness in Brightness.values) {
        await host(
          tester,
          AdminWorkspacePage(session: WorkspaceSession()),
          brightness: brightness,
          size: const Size(320, 780),
          scale: 1.3,
        );
        expect(tester.takeException(), isNull);
        for (final area in ['application', 'communication', 'administration']) {
          await tester.tap(find.byKey(ValueKey('admin-space-$area')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: area);
        }
        await host(
          tester,
          AdminWorkspacePage(session: WorkspaceSession()),
          brightness: brightness,
        );
        final boundary =
            capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.5);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!.buffer.asUint8List();
          image.dispose();
          final file = File('build/admin-preview/home-${brightness.name}.png');
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(bytes);
        });
        for (final area in ['application', 'communication', 'administration']) {
          await tester.tap(find.byKey(ValueKey('admin-space-$area')));
          await tester.pumpAndSettle();
          final areaBoundary =
              capture.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await areaBoundary.toImage(pixelRatio: 1.5);
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List();
            image.dispose();
            File(
              'build/admin-preview/$area-${brightness.name}.png',
            ).writeAsBytesSync(bytes);
          });
        }
      }
      await tester.binding.setSurfaceSize(null);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('review-only editor displays content without writable controls', (
    tester,
  ) async {
    final session = WorkspaceSession({'admin.enter', 'catalogs.review'});
    await host(
      tester,
      AdminWorkspaceEditor(
        session: session,
        section: 'sakinah',
        record: {'title': 'محتوى للمراجعة'},
        metadata: {...session.metadata, 'can_edit': false},
      ),
    );
    expect(find.text('محتوى للمراجعة'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('حفظ'), findsNothing);
    expect(session.calls, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'admin imports a bundled cue through the media API without publishing a catalog',
    (tester) async {
      final session = WorkspaceSession();
      await host(tester, AdminAudioImportPage(session: session));
      await tester.tap(find.text('اختيار من المصادر الموجودة'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('نداء أذكار الصباح'));
      await tester.pumpAndSettle();
      expect(find.text('المصدر المختار: نداء أذكار الصباح'), findsOneWidget);
      expect(session.calls, isEmpty);
      await tester.tap(find.text('تنزيل الملفات إلى الخادم'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(session.calls, hasLength(1));
      expect(session.calls.single.$2, 'workspace/audio/media');
      expect(find.text('التسجيل جاهز'), findsOneWidget);
      expect(find.text('استخدام الملفات في مسودة التسجيل'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.binding.setSurfaceSize(null);
    },
  );

  test(
    'managed snapshots preserve offline fallbacks and reject corrupt references',
    () {
      final quran = QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final seed = <String, dynamic>{
        'schema_version': 1,
        'daily': [],
        'audio': [],
        'sakinah': [
          for (final path in [
            'calm',
            'peace',
            'gratitude',
            'repentance',
            'trust',
          ])
            {
              'id': path,
              'name': 'مسار اختبار',
              'tagline': 'وصف اختبار',
              'dhikr': <String>[],
              'verses': ['2:201'],
              'closing_dua': 'نص اختبار',
              'closing_source': 'مصدر اختبار',
            },
        ],
      };
      seed['adhkar'] = jsonDecode(
        File('assets/religious/adhkar.json').readAsStringSync(),
      );
      seed['smart-reminders'] = [
        {
          'id': 'smart',
          'published': false,
          'item_ids': [],
          'floating_snooze_minutes': 7,
        },
      ];
      final parsed = ManagedAppContent.parse(jsonEncode(seed), quran);
      expect(parsed.floatingSnoozeMinutes, 7);
      expect(parsed.smartReminderIds, isNull);
      expect(parsed.sakinah.length, 5);
      expect(parsed.adhkar.groups, isNotEmpty);
      seed['tafsirs'] = [
        {'id': '91', 'title': 'تفسير السعدي', 'published': true},
        {'id': '15', 'title': 'تفسير الطبري', 'published': false},
      ];
      ManagedAppContent.parse(jsonEncode(seed), quran).activateAudio();
      expect(availableTafsirSources(91).containsKey(15), isFalse);
      expect(availableTafsirSources(15).containsKey(15), isTrue);
      expect(tafsirSources[15], 'تفسير الطبري');
      seed['daily'] = [
        {'date': '2026-11-03', 'verse_key': '999:999', 'published': true},
      ];
      expect(
        () => ManagedAppContent.parse(jsonEncode(seed), quran),
        throwsFormatException,
      );
      expect(
        () => ManagedAppContent.verify({
          'schema': 1,
          'payload': '{}',
          'bytes': 2,
          'sha256': 'wrong',
        }),
        throwsFormatException,
      );
    },
  );
  testWidgets('Quran source import downloads only the chosen surahs', (
    tester,
  ) async {
    final session = WorkspaceSession();
    await host(
      tester,
      AdminAudioImportPage(session: session, initialType: 'recitation'),
    );
    final catalog = await tester.runAsync(QuranAudioCatalog.load);
    final source = catalog!.recitations.firstWhere(
      (r) => !r.verseAudio && !r.id.startsWith('managed:'),
    );
    final selected = (source.chapters.toList()..sort()).take(2).toList();
    await tester.tap(find.text('اختيار من المصادر الموجودة'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.tap(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ListTile),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختيار السور (0)'));
    await tester.pumpAndSettle();
    for (final n in selected) {
      await tester.tap(find.text('سورة $n'));
      await tester.pump();
    }
    await tester.tap(find.text('اختيار'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تنزيل الملفات إلى الخادم'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    final downloads = session.calls
        .where((c) => c.$2 == 'workspace/audio/media')
        .toList();
    expect(downloads, hasLength(2));
    for (var i = 0; i < 2; i++) {
      final data = downloads[i].$3 as Map;
      expect(data['type'], 'recitation');
      expect(data['surah'], selected[i]);
      expect(
        data['url'],
        '${source.server}${selected[i].toString().padLeft(3, '0')}.mp3',
      );
    }
    expect(find.text('اكتمل 2 سورة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });
  testWidgets(
    'admin full reading source keeps its group and pins the imported source',
    (tester) async {
      final session = WorkspaceSession();
      await host(
        tester,
        AdminAudioImportPage(
          session: session,
          initialType: 'adhkar_recitation',
        ),
      );
      await tester.runAsync(DhikrRecitationCatalog.load);
      await tester.tap(find.text('اختيار من المصادر الموجودة'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('أذكار المساء — مشاري العفاسي'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'المساء'))
            .selected,
        true,
      );
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'الصباح'))
            .selected,
        false,
      );
      await tester.tap(find.text('تنزيل الملفات إلى الخادم'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      final payload = session.calls.single.$3 as Map;
      expect(payload['type'], 'adhkar_recitation');
      expect(payload['source_id'], 'afasy-evening');
      expect(payload['url'], contains('ar_1434_Azkar_AlMsa.mp3'));
      expect(find.text('التسجيل جاهز'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.binding.setSurfaceSize(null);
    },
  );
}
