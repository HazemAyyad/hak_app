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
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';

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
  }) async {
    calls.add((method, path, data));
    return method == 'GET' ? metadata : {'saved': true};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final capture = GlobalKey();
  Future<void> host(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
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
      expect(find.text('قصة جديدة'), findsOneWidget);
      expect(find.text('حلقات الذكر'), findsNothing);
      await tester.tap(find.text('رسالة جديدة'));
      await tester.pumpAndSettle();
      expect(session.calls.first.$2, startsWith('workspace/messages?'));
      expect(find.textContaining('إضافة: رسائل حق'), findsOneWidget);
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
      final parsed = ManagedAppContent.parse(jsonEncode(seed), quran);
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
}
