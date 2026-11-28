import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart';
import 'package:haq_app/features/quran/presentation/quran_account.dart';
import 'quran_media_test.dart' show StubHttp;

void main() {
  late QuranController controller;
  late AppAppearance appearance;
  final calls = <RequestOptions>[];
  setUp(() async {
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appearance = AppAppearance(prefs);
    final dio = Dio()
      ..httpClientAdapter = StubHttp((request) {
        calls.add(request);
        final Object data;
        if (request.path.endsWith('/capabilities')) {
          data = {'google': true, 'facebook': true, 'recovery': false};
        } else if (request.path.endsWith('/register') ||
            request.path.endsWith('/login')) {
          data = {
            'account': {
              'id': 81,
              'name': 'Test reader',
              'email': 'reader@example.test',
            },
            'token': 'test-session',
          };
        } else {
          data = {
            'entities': {},
            'revision': 0,
            'acknowledged': [],
            'conflicts': [],
          };
        }
        return ResponseBody.fromString(
          jsonEncode({'data': data}),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });
    controller = QuranController(
      initialRepository: QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
      preferences: prefs,
      accountFactory: (c) => QuranAccount(c, dio: dio),
    );
    await controller.load();
  });
  tearDown(() {
    controller.dispose();
    appearance.dispose();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppearanceScope(
        controller: appearance,
        child: MaterialApp(
          home: Scaffold(body: QuranAccountPage(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final provider in ['Google', 'Facebook']) {
    testWidgets('$provider sign in starts without a public username form', (
      tester,
    ) async {
      await open(tester);
      await tester.ensureVisible(find.widgetWithText(OutlinedButton, provider));
      await tester.tap(find.widgetWithText(OutlinedButton, provider));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('اسم المستخدم للحساب الجديد'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final register in [false, true]) {
    testWidgets(
      'email ${register ? 'registration' : 'login'} is visible first and submits correctly',
      (tester) async {
        await open(tester);
        expect(find.byType(TextFormField), findsNWidgets(2));
        expect(
          find.byKey(const ValueKey('account-email-toggle')),
          findsNothing,
        );
        expect(
          tester.getTopLeft(find.byType(TextFormField).first).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(const ValueKey('account-social-buttons')),
                )
                .dy,
          ),
        );
        final google = find.widgetWithText(OutlinedButton, 'Google');
        final facebook = find.widgetWithText(OutlinedButton, 'Facebook');
        expect(tester.getTopLeft(google).dy, tester.getTopLeft(facebook).dy);
        if (register) {
          await tester.ensureVisible(find.text('إنشاء حساب جديد'));
          await tester.tap(find.text('إنشاء حساب جديد'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextFormField).at(0),
            'Test reader',
          );
        }
        await tester.enterText(
          find.byType(TextFormField).at(register ? 1 : 0),
          'reader@example.test',
        );
        await tester.enterText(
          find.byType(TextFormField).at(register ? 2 : 1),
          'test-password-123',
        );
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pumpAndSettle();
        final submit = find.widgetWithText(
          FilledButton,
          register ? 'إنشاء الحساب' : 'تسجيل الدخول',
        );
        await tester.ensureVisible(submit);
        await tester.runAsync(() async {
          await tester.tap(submit);
          await Future<void>.delayed(const Duration(milliseconds: 250));
        });
        await tester.pumpAndSettle();
        final request = calls.singleWhere(
          (r) => r.path.endsWith(register ? '/register' : '/login'),
        );
        expect((request.data as Map)['email'], 'reader@example.test');
        expect((request.data as Map)['password'], 'test-password-123');
        expect(
          controller.account.profile?['id'],
          81,
          reason: controller.account.error,
        );
        expect(find.text('متصل بحسابك'), findsOneWidget);
        expect(
          controller.preferences!.getBool('religious.activity.mergeGuest.81'),
          isFalse,
        );
        expect(find.text('مزامنة الآن'), findsNothing);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }
}
