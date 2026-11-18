import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/admin/data/association_store.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart' show operationId;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late AssociationStore store;
  setUp(() async {
    store = await AssociationStore.open(
      '1',
      key: SecretKey(List.filled(32, 7)),
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
  });
  tearDown(() => store.close());

  test(
    'queued beneficiary data is encrypted, stable on retries and cannot change identity',
    () async {
      final id = operationId();
      final payload = {
        'operation_id': id,
        'record': {
          'national_id': '123456789',
          'full_name': 'Private beneficiary',
        },
      };
      await store.enqueue(id, 'POST', 'records/beneficiaries', payload);
      await store.enqueue(id, 'POST', 'records/beneficiaries', payload);
      final rows = await store.database.query('association_queue');
      expect(rows, hasLength(1));
      expect(jsonEncode(rows), isNot(contains('Private beneficiary')));
      expect(jsonEncode(rows), isNot(contains('123456789')));
      expect((await store.queue()).single['input'], payload);
      await expectLater(
        store.enqueue(id, 'POST', 'records/beneficiaries', {
          ...payload,
          'record': {'full_name': 'Changed'},
        }),
        throwsStateError,
      );
    },
  );

  test(
    'account partition and authenticated encryption prevent cached data substitution',
    () async {
      await store.cache('records/beneficiaries', {
        'items': [
          {'full_name': 'Private'},
        ],
      });
      final row = (await store.database.query('association_cache')).single;
      await store.database.insert('association_cache', {
        ...row,
        'name': 'records/events',
      });
      await expectLater(
        store.cached('records/events'),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
      await store.database.update(
        'association_cache',
        {'account': '2'},
        where: 'name = ?',
        whereArgs: ['records/beneficiaries'],
      );
      expect(await store.cached('records/beneficiaries'), isNull);
    },
  );

  test(
    'conflicts retain their full draft until explicitly discarded',
    () async {
      final id = operationId();
      await store.enqueue(id, 'POST', 'confirm/delivery', {
        'operation_id': id,
        'invitation_id': 12,
        'reason': 'Saved draft',
      });
      await store.state(id, 'conflict', error: '409');
      final row = (await store.queue()).single;
      expect(row['state'], 'conflict');
      expect((row['input'] as Map)['reason'], 'Saved draft');
      await store.remove(id);
      expect(await store.queue(), isEmpty);
    },
  );
}
