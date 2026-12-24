import 'package:haq_app/features/association/presentation/association_portal_page.dart';
import 'package:haq_app/features/association/presentation/association_searchable_select.dart';
import 'package:cryptography/cryptography.dart';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/account/data/app_session.dart';
import 'package:haq_app/features/admin/data/association_repository.dart';
import 'package:haq_app/features/admin/data/association_store.dart';
import 'package:haq_app/features/admin/presentation/association_form_designer.dart';
import 'package:haq_app/features/admin/presentation/association_records_page.dart';
import 'package:haq_app/features/admin/presentation/association_system_page.dart';
import 'package:haq_app/features/admin/presentation/association_report_page.dart';
import 'package:haq_app/features/admin/presentation/admin_quran_reference_page.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/association/presentation/association_guard.dart';
import 'package:haq_app/features/association/presentation/association_family_requests_page.dart';
import 'package:haq_app/features/association/presentation/association_legacy_form_page.dart';
import 'package:haq_app/app_loading.dart';
import 'package:haq_app/features/association/data/association_portal_repository.dart';
import 'package:haq_app/features/association/data/association_conversations_repository.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart' show operationId;
import 'package:haq_app/features/association/presentation/association_labels.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/features/admin/presentation/admin_workspace_home.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class AssociationSession extends ChangeNotifier implements AppSession {
  @override
  Map<String, dynamic>? profile = {'id': 1};
  @override
  bool get admin => true;
  @override
  bool get verified => true;
  @override
  List<String> get areas => ['association'];
  @override
  bool can(String key) => true;
  final calls = <(String, String, Object?)>[];
  Map<String, dynamic> Function(String, String, Object?)? respond;
  @override
  Future<Map<String, dynamic>> adminRequest(
    String method,
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    calls.add((method, path, data));
    return respond?.call(method, path, data) ?? {'saved': true};
  }

  void switchAccount() {
    profile = {'id': 2};
    notifyListeners();
  }

  @override
  Future<Map<String, dynamic>> associationRequest(
    String method,
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    calls.add((method, path, data));
    return respond?.call(method, path, data) ?? {'saved': true};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late AssociationStore store;
  late AssociationSession session;
  late AssociationRepository repository;
  setUp(() async {
    store = await AssociationStore.open(
      '1',
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
      key: SecretKey(List.filled(32, 8)),
    );
    session = AssociationSession();
    repository = AssociationRepository(session, store);
  });
  tearDown(() async {
    repository.dispose();
    await store.close();
    session.dispose();
  });

  testWidgets(
    'searchable select matches Arabic options and preserves the selected value',
    (tester) async {
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssociationSearchableSelect<String>(
              items: const [
                DropdownMenuItem(value: 'cairo', child: Text('القاهرة')),
                DropdownMenuItem(
                  value: 'alexandria',
                  child: Text('الإسكندرية'),
                ),
              ],
              onChanged: (value) => selected = value,
              decoration: const InputDecoration(labelText: 'المحافظة'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('المحافظة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'الاسكندر');
      await tester.pumpAndSettle();
      expect(find.text('القاهرة'), findsNothing);
      await tester.tap(find.text('الإسكندرية'));
      await tester.pumpAndSettle();
      expect(selected, 'alexandria');
      expect(find.text('الإسكندرية'), findsOneWidget);
    },
  );
  testWidgets(
    'correction explains the request and shows only authorized fields',
    (tester) async {
      session.respond = (_, __, ___) => {
        'title': 'طلب مساعدة',
        'accepting': false,
        'submission': {
          'status': 'correction_requested',
          'reason': 'يرجى تحديث العنوان',
          'editable_fields': ['address'],
          'answers': {'address': 'عنوان تجريبي', 'locked': 'اسم تجريبي'},
        },
        'fields': [
          {'key': 'address', 'label': 'العنوان', 'type': 'text'},
          {'key': 'locked', 'label': 'الاسم الكامل', 'type': 'text'},
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: AssociationPortalFormPage(
            repository: AssociationPortalRepository(session, store),
            formId: 12,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
      expect(find.text('يلزم تصحيح بعض الحقول'), findsOneWidget);
      expect(find.textContaining('يرجى تحديث العنوان'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('اسم تجريبي'), findsNothing);
      expect(find.text('إعادة إرسال الطلب'), findsOneWidget);
    },
  );

  testWidgets(
    'legacy correction submits only the authorized field and revision',
    (tester) async {
      session.respond = (method, path, data) {
        if (method == 'GET') {
          return {
            'form': {
              'status': 'correction_requested',
              'reason': 'حدّث العنوان',
            },
            'read_only': false,
            'correction_revision': 'qa-correction-revision',
            'initial': {'address': 'Old address'},
            'family': [],
            'groups': [],
            'fields': [
              {
                'key': 'address',
                'type': 'text',
                'label': 'العنوان',
                'required': true,
              },
            ],
          };
        }
        expect(path, 'legacy-forms/wheelchair/submit');
        expect(Map.fromEntries((data as FormData).fields), {
          'address': 'New address',
          'correction_revision': 'qa-correction-revision',
        });
        return {'submitted': true};
      };
      await tester.pumpWidget(
        MaterialApp(
          home: AssociationLegacyFormPage(
            repository: AssociationPortalRepository(session, store),
            form: 'wheelchair',
            title: 'طلب كرسي متحرك',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('حدّث العنوان'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'New address');
      await tester.tap(find.text('إعادة إرسال الطلب'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'legacy service renders native fields and submits using multipart API with a success alert',
    (tester) async {
      session.respond = (method, path, data) {
        if (method == 'GET') {
          return {
            'form': {'status': null},
            'read_only': false,
            'initial': {},
            'family': [],
            'groups': [],
            'fields': [
              {
                'key': 'notes',
                'type': 'text',
                'label': 'ملاحظات',
                'label_en': 'Notes',
                'required': true,
              },
            ],
          };
        }
        expect(path, 'legacy-forms/sacrifice/submit');
        expect((data as FormData).fields.single.value, 'QA native');
        return {'submitted': true};
      };
      await tester.pumpWidget(
        MaterialApp(
          home: AssociationLegacyFormPage(
            repository: AssociationPortalRepository(session, store),
            form: 'sacrifice',
            title: 'تسجيل الأضاحي',
          ),
        ),
      );
      expect(find.byType(AppLoadingSkeleton), findsOneWidget);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(TextFormField), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'QA native');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(session.calls.last.$1, 'POST');
    },
  );

  test(
    'offline delivery can use pending attendance for the same invitation',
    () async {
      const identity = '123456789';
      const time = '2026-12-20T10:00:00Z';
      final person = {
        'id': 1,
        'national_id': identity,
        'identity_hash': 'sample',
      };
      await store.cache(repository.scanKey('delivery', identity), {
        'beneficiary': person,
        'events': [
          {'id': 12, 'attended_at': null},
          {'id': 13, 'attended_at': null},
        ],
      });
      await repository.queueOnly('POST', 'confirm/attendance', {
        'invitation_id': 12,
        'identity_hash': person['identity_hash'],
        'occurred_at': time,
      });
      session.respond = (_, path, _) => throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
      final result = await repository.scan('delivery', identity);
      final invitations = result['events'] as List;
      expect(invitations.first['attended_at'], time);
      expect(invitations.first['_pending'], isTrue);
      expect(invitations.last['attended_at'], isNull);
    },
  );

  test(
    'staff offline operation survives reconnect with the same operation ID',
    () async {
      var offline = true;
      session.respond = (method, path, data) {
        if (offline) {
          throw DioException(
            requestOptions: RequestOptions(path: path),
            type: DioExceptionType.connectionError,
          );
        }
        return {'saved': true};
      };
      const path = 'attendance/excuse';
      final result = await repository.submit('POST', path, {
        'invitation_id': 12,
        'reason': 'Beneficiary called',
      });
      expect(result['queued'], isTrue);
      await repository.sync();
      expect(await store.queue(), hasLength(1));
      offline = false;
      await repository.sync();
      expect(await store.queue(), isEmpty);
      final attempts = session.calls.where(
        (call) => call.$2 == 'association/$path',
      );
      expect(attempts, hasLength(3));
      expect(attempts.map((call) => (call.$3 as Map)['operation_id']).toSet(), {
        result['operation_id'],
      });
    },
  );

  test(
    'beneficiary chat retains one offline message and its operation ID on reconnect',
    () async {
      final chat = AssociationConversationsRepository(session, store);
      const path = 'threads/41/messages';
      var offline = true;
      session.respond = (method, requestPath, data) {
        expect(method, 'POST');
        expect(requestPath, path);
        if (offline) {
          throw DioException(
            requestOptions: RequestOptions(path: requestPath),
            type: DioExceptionType.connectionError,
          );
        }
        return {
          'record': {'id': 85},
        };
      };
      expect((await chat.submit(path, {'body': 'QA message'}))['queued'], true);
      expect(await chat.pending(41), hasLength(1));
      expect(await chat.pending(42), isEmpty);
      final operation = (session.calls.single.$3 as Map)['operation_id'];
      offline = false;
      await chat.sync();
      expect(await chat.pending(41), isEmpty);
      expect((session.calls.last.$3 as Map)['operation_id'], operation);
      expect((session.calls.last.$3 as Map)['body'], 'QA message');
      session.switchAccount();
      await expectLater(
        chat.submit(path, {'body': 'Other account'}),
        throwsStateError,
      );
      expect(session.calls, hasLength(2));
    },
  );

  testWidgets(
    'beneficiary sees their family request status and loses access after account switch',
    (tester) async {
      session.respond = (method, path, data) => {
        'items': [
          {
            'record': {'full_name': 'Family request test', 'relation': 'child'},
            'status': 'rejected',
            'reason': 'Review reason',
          },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: AssociationFamilyRequestsPage(
            repository: AssociationPortalRepository(session, store),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('Family request test'), findsOneWidget);
      expect(find.textContaining('Review reason'), findsOneWidget);
      expect(
        session.calls.where((call) => call.$2 == 'profile/family-requests'),
        hasLength(1),
      );
      session.switchAccount();
      await tester.pumpAndSettle();
      expect(find.text('Family request test'), findsNothing);
    },
  );

  testWidgets(
    'association interface follows app language while authored content stays untouched',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app.language.v1': 'en'});
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    const AssociationText('حفظ تعديلاتي'),
                    const AssociationText('فك ارتباط الجهاز'),
                    const Text('رفض'),
                    Text(
                      associationFieldLabel(context, {
                        'label': 'رقم الهوية',
                        'label_en': 'National ID',
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Save my changes'), findsOneWidget);
      expect(find.text('Unlink device'), findsOneWidget);
      expect(find.text('National ID'), findsOneWidget);
      expect(find.text('رفض'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      localization.dispose();
      SharedPreferences.setMockInitialValues({});
    },
  );

  testWidgets(
    'dashboard navigation uses English section names from the selected app language',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app.language.v1': 'en'});
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: MaterialApp(
            home: AdminWorkspaceHome(
              links: [
                AdminWorkspaceLink(
                  id: 'library',
                  title: 'المكتبة الدينية',
                  subtitle: 'النصوص والمصادر',
                  group: 'المكتبة الدينية',
                  icon: Icons.menu_book_outlined,
                  area: AdminWorkspaceArea.content,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Administration'), findsOneWidget);
      expect(find.text('Application'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('admin-space-application')));
      await tester.pumpAndSettle();
      expect(find.text('Religious library'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      localization.dispose();
      SharedPreferences.setMockInitialValues({});
    },
  );

  Future<void> open(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: page,
                  ),
                ),
              ),
              child: const Text('فتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
  }

  test(
    'portal sync retains conflicting edits and continues unrelated confirmations',
    () async {
      final first = operationId(),
          second = operationId(),
          third = operationId();
      await store.enqueue(first, 'PUT', 'profile', {
        'record': {'address': 'Old edit'},
      }, authority: 'portal');
      await store.enqueue(second, 'PUT', 'profile', {
        'record': {'address': 'Later edit'},
      }, authority: 'portal');
      await store.enqueue(third, 'POST', 'inbox/8/acknowledge', {
        'action': 'confirmed',
      }, authority: 'portal');
      session.respond = (_, path, _) {
        if (path == 'profile')
          throw DioException(
            requestOptions: RequestOptions(path: path),
            response: Response(
              requestOptions: RequestOptions(path: path),
              statusCode: 409,
            ),
          );
        return {'saved': true};
      };
      await AssociationPortalRepository(session, store).syncReceipts();
      expect(session.calls.map((call) => call.$2), [
        'profile',
        'inbox/8/acknowledge',
      ]);
      final queued = await store.queue(authority: 'portal');
      expect(queued, hasLength(2));
      expect(queued.first['state'], 'conflict');
      expect((queued.last['input'] as Map)['record'], {
        'address': 'Later edit',
      });
    },
  );

  testWidgets(
    'record edit sends only changed fields with the exact original revision',
    (tester) async {
      await open(
        tester,
        AssociationRecordEditor(
          repository: repository,
          module: 'beneficiaries',
          metadata: {
            'can_edit': true,
            'actions': <String>[],
            'fields': [
              {'key': 'full_name', 'label': 'الاسم', 'type': 'text'},
              {'key': 'address', 'label': 'العنوان', 'type': 'text'},
            ],
          },
          record: {
            'id': 4,
            '_label': 'اسم المستفيد',
            '_revision': 'original-revision',
            'full_name': 'Original',
            'address': 'Old',
          },
        ),
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'Changed address',
      );
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pumpAndSettle();
      final call = session.calls.single;
      expect(call.$1, 'PUT');
      expect(call.$2, 'association/records/beneficiaries/4');
      final input = call.$3 as Map;
      expect(input['expected_revision'], 'original-revision');
      expect(input['record'], {'address': 'Changed address'});
      expect(input['operation_id'], isNotEmpty);
      expect(await store.queue(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('typing an unsaved change activates the navigation guard', (
    tester,
  ) async {
    await open(
      tester,
      AssociationRecordEditor(
        repository: repository,
        module: 'beneficiaries',
        metadata: {
          'can_edit': true,
          'fields': [
            {'key': 'address', 'label': 'العنوان', 'type': 'text'},
          ],
        },
        record: {
          'id': 4,
          '_label': 'ملف',
          '_revision': 'old',
          'address': 'Old',
        },
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'Draft');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('مغادرة التعديل'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(session.calls, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'switching accounts hides an open beneficiary screen immediately',
    (tester) async {
      await open(
        tester,
        AssociationGuard(
          session: session,
          account: '1',
          admin: true,
          child: const Scaffold(body: Text('اسم خاص للمستفيد')),
        ),
      );
      expect(find.text('اسم خاص للمستفيد'), findsOneWidget);
      session.switchAccount();
      await tester.pumpAndSettle();
      expect(find.text('اسم خاص للمستفيد'), findsNothing);
      expect(find.textContaining('انتهى الوصول'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('form designer keeps the submitted schema and saves as a draft', (
    tester,
  ) async {
    await open(
      tester,
      AssociationFormDesigner(
        repository: repository,
        metadata: {'can_create': true},
        record: {
          'title': 'خدمة جديدة',
          'fields': [
            {
              'key': 'stable_phone',
              'label': 'الهاتف',
              'type': 'text',
              'required': true,
            },
          ],
          'audience': {
            'category_ids': [2],
          },
          'review_categories': [2],
        },
      ),
    );
    await tester.tap(find.text('حفظ النموذج'));
    await tester.pumpAndSettle();
    expect(session.calls.single.$2, 'association/records/forms');
    final record = (session.calls.single.$3 as Map)['record'] as Map;
    expect(record['status'], 'draft');
    expect(record['capacity'], isNull);
    expect((record['fields'] as List).single['key'], 'stable_phone');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'wheelchair review uses server decisions and requires a rejection reason',
    (tester) async {
      await open(
        tester,
        AssociationRecordEditor(
          repository: repository,
          module: 'wheelchair-requests',
          metadata: {
            'can_edit': false,
            'fields': [],
            'actions': ['review'],
            'action_forms': {
              'review': [
                {
                  'key': 'status',
                  'type': 'select',
                  'label': 'القرار',
                  'required': true,
                  'options': [
                    {'value': 'approved_second', 'label': 'المرحلة الثانية'},
                    {'value': 'rejected_previous', 'label': 'سبق الاستفادة'},
                  ],
                },
                {
                  'key': 'reason',
                  'type': 'textarea',
                  'label': 'سبب الرفض',
                  'required': false,
                },
              ],
            },
          },
          record: {
            'id': 7,
            '_revision': 'chair-revision',
            '_label': 'طلب كرسي',
          },
        ),
      );
      await tester.tap(find.text('مراجعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-status')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سبق الاستفادة').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
      expect(find.text('هذا الحقل مطلوب'), findsOneWidget);
      expect(session.calls, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey('action-reason')),
        'استفاد سابقًا من البرنامج',
      );
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
      final input = session.calls.single.$3 as Map;
      expect(input['status'], 'rejected_previous');
      expect(input['expected_revision'], 'chair-revision');
      expect(input['reason'], 'استفاد سابقًا من البرنامج');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'case review accepts an explicit false decision and keeps all opinion fields',
    (tester) async {
      await open(
        tester,
        AssociationRecordEditor(
          repository: repository,
          module: 'cases-patients',
          metadata: {
            'fields': [],
            'actions': ['review'],
            'action_forms': {
              'review': [
                {
                  'key': 'case_description',
                  'label': 'وصف',
                  'type': 'textarea',
                  'required': true,
                },
                {
                  'key': 'researcher_opinion',
                  'label': 'رأي',
                  'type': 'textarea',
                  'required': true,
                },
                {
                  'key': 'deserves_support',
                  'label': 'الاستحقاق',
                  'type': 'select',
                  'required': true,
                  'options': [
                    {'value': true, 'label': 'تستحق'},
                    {'value': false, 'label': 'لا تستحق'},
                  ],
                },
                {
                  'key': 'deserve_reason',
                  'label': 'سبب',
                  'type': 'textarea',
                  'required': true,
                },
              ],
            },
          },
          record: {'id': 8, '_revision': 'case-revision', '_label': 'حالة'},
        ),
      );
      await tester.tap(find.text('مراجعة'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('action-case_description')),
        'وصف الحالة',
      );
      await tester.enterText(
        find.byKey(const ValueKey('action-researcher_opinion')),
        'رأي الباحث',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('action-deserves_support')),
      );
      await tester.tap(find.byKey(const ValueKey('action-deserves_support')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('لا تستحق').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('action-deserve_reason')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('action-deserve_reason')),
        'سبب القرار',
      );
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
      final input = session.calls.single.$3 as Map;
      expect(input['deserves_support'], false);
      expect(input['researcher_opinion'], 'رأي الباحث');
      expect(input['deserve_reason'], 'سبب القرار');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('read-only device details never expose the unlink action', (
    tester,
  ) async {
    session.respond = (_, _, _) => {
      'record': {
        'id': 9,
        'account_id': 2,
        'name': 'Owner',
        'label': 'Phone',
        'platform': 'android',
        'push_registered': false,
      },
      'can_revoke': false,
      'active_sessions': 1,
      'device_limit': 1,
    };
    await open(tester, AssociationDevicePage(repository: repository, id: 9));
    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('فك ارتباط الجهاز'), findsNothing);
    expect(session.calls.single.$2, 'association/devices/9');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a stale settings save keeps the typed input for conflict review',
    (tester) async {
      session.respond = (method, path, input) {
        if (method == 'PUT')
          throw DioException(
            requestOptions: RequestOptions(path: path),
            response: Response(
              requestOptions: RequestOptions(path: path),
              statusCode: 409,
            ),
          );
        return {
          'record': {'contact_phone': '111'},
          'revision': 'server-revision',
          'can_edit': true,
          'services': [],
        };
      };
      await open(
        tester,
        AssociationSystemPage(
          repository: repository,
          module: 'settings',
          title: 'الإعدادات',
        ),
      );
      final field = find.byKey(const ValueKey('setting-contact_phone'));
      await tester.enterText(field, '222');
      await tester.pump();
      await tester.ensureVisible(find.text('حفظ الإعدادات'));
      await tester.tap(find.text('حفظ الإعدادات'));
      await tester.pumpAndSettle();
      expect((tester.widget<TextFormField>(field)).controller!.text, '222');
      final update = session.calls.last.$3 as Map;
      expect(update['record'], {'contact_phone': '222'});
      expect(update['expected_revision'], 'server-revision');
      expect((await store.queue()).single['state'], 'conflict');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('report preview applies search without issuing a write', (
    tester,
  ) async {
    session.respond = (_, _, _) => {
      'name': 'report.csv',
      'rows': 0,
      'columns': ['id', 'full_name'],
      'sample': [],
    };
    await open(
      tester,
      AssociationReportPage(
        repository: repository,
        module: 'beneficiaries',
        title: 'التقرير',
      ),
    );
    await tester.enterText(find.byType(TextField), '123456789');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    final uri = Uri.parse(session.calls.last.$2);
    expect(uri.queryParameters['q'], '123456789');
    expect(uri.queryParameters['metadata'], '1');
    expect(session.calls.every((call) => call.$1 == 'GET'), true);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'event report filters request each invitation state from the API',
    (tester) async {
      session.respond = (_, _, _) => {
        'name': 'report.csv',
        'rows': 0,
        'columns': ['id', 'full_name', 'response', 'withdrawn_at'],
        'sample': [],
      };
      await open(
        tester,
        AssociationReportPage(
          repository: repository,
          module: 'message-log',
          title: 'تقرير الفعالية',
        ),
      );
      const statuses = {
        'opened': 'تمت قراءة الدعوة',
        'not_opened': 'لم تسجل قراءة الدعوة',
        'receipt_confirmed': 'تم تأكيد استلام الدعوة',
        'receipt_unconfirmed': 'لم يؤكد استلام الدعوة',
        'will_attend': 'أكد الحضور المتوقع',
        'no_response': 'لم يرد على الدعوة',
        'excused': 'اعتذروا',
        'withdrawn': 'دعوة مسحوبة',
      };
      for (final entry in statuses.entries) {
        await tester.tap(find.byType(AssociationSearchableSelect<String>));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, entry.value);
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry.value).last);
        await tester.pumpAndSettle();
        final uri = Uri.parse(session.calls.last.$2);
        expect(uri.queryParameters['event_status'], entry.key);
        expect(uri.queryParameters['metadata'], '1');
      }
      expect(session.calls.every((call) => call.$1 == 'GET'), true);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Quran admin browser searches the bundled canonical reference without editing',
    (tester) async {
      final repository = await tester.runAsync(QuranRepository.load);
      await open(tester, AdminQuranReferencePage(repository: repository));
      expect(find.text('Results: 6236'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('admin-quran-search')),
        '٢:٢٥٥',
      );
      await tester.pumpAndSettle();
      expect(find.text('Results: 1'), findsOneWidget);
      expect(find.text(repository!.byKey['2:255']!.text), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(session.calls, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey('admin-quran-search')),
        '999:999',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching verses'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('system screens remain usable on narrow phones and enlarged text', (
    tester,
  ) async {
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    final icon = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icon.existsSync())
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icon.readAsBytesSync())),
          ))
          .load();
    session.respond = (_, path, _) {
      if (path == 'association/settings')
        return {
          'record': {
            'contact_phone': '0599000000',
            'contact_email': 'support@example.test',
          },
          'revision': 'r',
          'can_edit': true,
          'attachment_max_bytes': null,
          'beneficiary_device_limit': 1,
          'event_duration_hours': 24,
          'services': [
            {'label': 'ربط إشعارات الهاتف', 'ready': false},
            {
              'label': 'آخر معالجة للمرفقات',
              'last_run': '2026-11-18T12:30:00+02:00',
            },
          ],
        };
      if (path == 'association/usage')
        return {
          'as_of': '2026-11-18T12:30:00+02:00',
          'presence_window_minutes': 5,
          'metrics': [
            {'label': 'حسابات التطبيق النشطة', 'value': 230},
            {'label': 'نشط خلال نافذة الاتصال الحالية', 'value': 12},
            {
              'label': 'تنزيلات متاجر التطبيقات',
              'value': null,
              'note':
                  'لم يُربط مصدر قياس المتاجر. عدد الحسابات والأجهزة لا يمثل عدد التنزيلات.',
            },
          ],
          'daily': [
            {'day': '2026-11-18', 'accounts': 32},
          ],
        };
      if (path.startsWith('association/devices?'))
        return {
          'total': 1,
          'items': [
            {
              'id': 1,
              'account_id': 2,
              'name': 'مستفيد للاختبار',
              'label': 'هاتف أندرويد',
              'last_seen_at': '2026-11-18T12:30:00+02:00',
            },
          ],
        };
      if (path.startsWith('association/exports/'))
        return {
          'rows': 1,
          'columns': ['id', 'full_name'],
          'sample': [
            {'id': 1, 'full_name': 'اسم مستفيد للاختبار'},
          ],
        };
      return {
        'record': {
          'id': 1,
          'account_id': 2,
          'name': 'مستفيد للاختبار',
          'label': 'هاتف أندرويد',
          'platform': 'android',
          'last_seen_at': '2026-11-18T12:30:00+02:00',
          'push_registered': true,
        },
        'active_sessions': 2,
        'device_limit': 1,
        'can_revoke': true,
      };
    };
    final capture = GlobalKey();
    try {
      for (final brightness in Brightness.values) {
        for (final kind in [
          'settings',
          'usage',
          'sessions',
          'device',
          'report',
        ]) {
          await tester.pumpWidget(const SizedBox());
          await tester.binding.setSurfaceSize(const Size(320, 780));
          final Widget page = kind == 'device'
              ? AssociationDevicePage(repository: repository, id: 1)
              : kind == 'report'
              ? AssociationReportPage(
                  repository: repository,
                  module: 'beneficiaries',
                  title: 'تقرير المستفيدين',
                )
              : AssociationSystemPage(
                  repository: repository,
                  module: kind,
                  title: {
                    'settings': 'إعدادات الجمعية',
                    'usage': 'تقارير الاستخدام',
                    'sessions': 'الأجهزة والجلسات',
                  }[kind]!,
                );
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
                  data: const MediaQueryData(
                    size: Size(320, 780),
                    textScaler: TextScaler.linear(1.3),
                  ),
                  child: RepaintBoundary(key: capture, child: page),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$kind ${brightness.name}',
          );
          final boundary =
              capture.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.5);
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List();
            image.dispose();
            final file = File(
              'build/admin-preview/$kind-${brightness.name}.png',
            );
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(bytes);
          });
        }
      }
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.binding.setSurfaceSize(null);
    }
  });
}
