import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/account/data/app_session.dart';
import 'package:haq_app/features/admin/presentation/admin_workspace_page.dart';

class DirectorySession extends ChangeNotifier implements AppSession {
  DirectorySession({this.moderate = false});
  final bool moderate;
  final calls = <String>[];
  @override
  bool get admin => true;
  @override
  Map<String, dynamic> get profile => {'id': 1};
  @override
  bool can(String permission) =>
      permission == 'accounts.manage' ||
      permission == 'admin.enter' ||
      moderate && permission == 'community.moderate';

  @override
  Future<Map<String, dynamic>> adminRequest(
    String method,
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    calls.add(path);
    final query = Uri.parse(path).queryParameters;
    return {
      'fields': <Map<String, dynamic>>[],
      'items': query['q'] == 'missing'
          ? <Map<String, dynamic>>[]
          : [
              {
                'id': 42,
                'name': 'سارة أحمد',
                'email': 'sara@example.test',
                'association_email': 'sara.association@example.test',
                'phone': '0599123456',
                'account_type': 'association_and_religious',
                'religious_account_id': 7,
                'active': false,
                'suspended': true,
                'created_at': '2026-11-01T12:00:00+02:00',
                'last_seen_at': null,
              },
            ],
      'can_create': false,
      'managed': false,
      'total': query['q'] == 'missing' ? 0 : 1,
      'counts': {
        'all': 120,
        'religious': 90,
        'association': 20,
        'association_and_religious': 10,
        'none': 0,
      },
      'has_more': query['page'] != '2',
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> host(
  WidgetTester tester,
  DirectorySession session, {
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            textScaler: TextScaler.linear(scale),
          ),
          child: AdminWorkspaceSection(session: session, section: 'accounts'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> openUser(WidgetTester tester) async {
  final user = find.text('سارة أحمد');
  await tester.scrollUntilVisible(
    user,
    180,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(user);
  await tester.pumpAndSettle();
  await tester.tap(user);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'directory separates identity, account status and participation with real totals',
    (tester) async {
      await host(tester, DirectorySession());
      expect(find.text('كل المستخدمين: 120'), findsOneWidget);
      expect(find.text('محتوى ديني: 90'), findsOneWidget);
      expect(find.text('النتائج المطابقة: 1'), findsOneWidget);
      await openUser(tester);
      expect(find.text('رقم الحساب'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('بريد حساب الجمعية'), findsOneWidget);
      expect(find.text('sara.association@example.test'), findsOneWidget);
      expect(find.text('تاريخ التسجيل في التطبيق'), findsOneWidget);
      expect(find.text('غير مسجّل'), findsOneWidget);
      expect(find.text('إيقاف المشاركة المجتمعية'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search, type and status filters are sent to server and reset pagination',
    (tester) async {
      final session = DirectorySession();
      await host(tester, session);
      await tester.enterText(find.byType(TextField), 'sara@example.test');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        Uri.parse(session.calls.last).queryParameters['q'],
        'sara@example.test',
      );
      await tester.tap(find.byKey(const ValueKey('accounts-type-')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('محتوى ديني').last);
      await tester.pumpAndSettle();
      expect(
        Uri.parse(session.calls.last).queryParameters['type'],
        'religious',
      );
      await tester.tap(find.byKey(const ValueKey('accounts-status-')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('غير مفعّل').last);
      await tester.pumpAndSettle();
      expect(
        Uri.parse(session.calls.last).queryParameters['status'],
        'inactive',
      );
      expect(Uri.parse(session.calls.last).queryParameters['page'], '1');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty search keeps category counts and shows zero matches', (
    tester,
  ) async {
    final session = DirectorySession();
    await host(tester, session);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('النتائج المطابقة: 0'), findsOneWidget);
    expect(find.text('كل المستخدمين: 120'), findsOneWidget);
    expect(find.text('لا توجد سجلات مطابقة.'), findsOneWidget);
    expect(find.text('سارة أحمد'), findsNothing);
  });

  testWidgets(
    'larger phone text stays readable and moderation requires its own grant',
    (tester) async {
      await host(tester, DirectorySession(moderate: true), scale: 1.4);
      await openUser(tester);
      expect(find.text('إيقاف المشاركة المجتمعية'), findsNothing);
      expect(find.text('استعادة المشاركة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
