import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart' as sql;

/// Separate encrypted storage for staff data, partitioned by the app account.
class AssociationStore {
  AssociationStore._(this.database, this.key, this.account);
  final sql.Database database;
  final SecretKey key;
  final String account;
  bool closing = false;
  final _pending = <Future<dynamic>>{};
  Future<T> _tracked<T>(Future<T> Function() apply) {
    if (closing) return Future<T>.error(StateError('Association store closed'));
    final future = Future<T>.sync(apply);
    _pending.add(future);
    return future.whenComplete(() => _pending.remove(future));
  }

  static final cipher = AesGcm.with256bits();
  static final _keys = <String, Future<SecretKey>>{};
  static Future<SecretKey> _accountKey(String account, FlutterSecureStorage storage) => _keys.putIfAbsent(account, () => (() async {
    final name = 'haq.association.key.$account.v1';
    final saved = await storage.read(key: name);
    if (saved != null) return SecretKey(base64Decode(saved));
    final secret = await cipher.newSecretKey();
    await storage.write(key: name, value: base64Encode(await secret.extractBytes()));
    return secret;
  })().catchError((Object error) { _keys.remove(account); throw error; }));

  static Future<AssociationStore> open(
    String account, {
    sql.DatabaseFactory? factory,
    String? path,
    SecretKey? key,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) async {
    if (!RegExp(r'^[1-9][0-9]*$').hasMatch(account)) {
      throw const FormatException('Invalid staff account');
    }
    final driver = factory ?? sql.databaseFactory;
    final db = await driver.openDatabase(
      path ?? '${await driver.getDatabasesPath()}/haq_association_v1.sqlite',
      options: sql.OpenDatabaseOptions(
        version: 2,
        singleInstance: false,
        onConfigure: (db) async {
          await db.rawQuery('PRAGMA journal_mode = WAL');
          await db.rawQuery('PRAGMA busy_timeout = 5000');
        },
        onUpgrade: (db, old, _) async {
          if (old < 2) {
            await db.execute(
              "ALTER TABLE association_queue ADD COLUMN authority TEXT NOT NULL DEFAULT 'admin'",
            );
            await db.execute(
              'ALTER TABLE association_queue ADD COLUMN payload_version INTEGER NOT NULL DEFAULT 1',
            );
          }
        },
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE association_cache (account TEXT NOT NULL, name TEXT NOT NULL, value TEXT NOT NULL, updated_at TEXT NOT NULL, PRIMARY KEY(account,name))',
          );
          await db.execute(
            "CREATE TABLE association_queue (id TEXT PRIMARY KEY, account TEXT NOT NULL, method TEXT NOT NULL, path TEXT NOT NULL, authority TEXT NOT NULL DEFAULT 'admin', payload_version INTEGER NOT NULL DEFAULT 2, value TEXT NOT NULL, state TEXT NOT NULL, error TEXT, created_at TEXT NOT NULL)",
          );
          await db.execute(
            'CREATE INDEX association_queue_account ON association_queue(account,created_at)',
          );
        },
      ),
    );
    try {
      final secret = key ?? await _accountKey(account, storage);
      return AssociationStore._(db, secret, account);
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<String> _seal(String context, Map<String, dynamic> data) async {
    final box = await cipher.encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: key,
      aad: utf8.encode('$account:$context'),
    );
    return jsonEncode({
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'body': base64Encode(box.cipherText),
    });
  }

  Future<Map<String, dynamic>> _open(String context, String value) async {
    final data = jsonDecode(value) as Map;
    final bytes = await cipher.decrypt(
      SecretBox(
        base64Decode(data['body'] as String),
        nonce: base64Decode(data['nonce'] as String),
        mac: Mac(base64Decode(data['mac'] as String)),
      ),
      secretKey: key,
      aad: utf8.encode('$account:$context'),
    );
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);
  }

  Future<void> cache(String name, Map<String, dynamic> data) =>
      _tracked(() => _cache(name, data));
  Future<void> _cache(String name, Map<String, dynamic> data) async {
    await database.insert('association_cache', {
      'account': account,
      'name': name,
      'value': await _seal('cache:$name', data),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: sql.ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> cached(String name) =>
      _tracked(() => _cached(name));
  Future<Map<String, dynamic>?> _cached(String name) async {
    final rows = await database.query(
      'association_cache',
      where: 'account = ? AND name = ?',
      whereArgs: [account, name],
    );
    if (rows.isEmpty) return null;
    return {
      ...await _open('cache:$name', rows.first['value'] as String),
      '_cached_at': rows.first['updated_at'],
    };
  }

  Future<void> enqueue(
    String id,
    String method,
    String path,
    Map<String, dynamic> input, {
    String authority = 'admin',
  }) => _tracked(() => _enqueue(id, method, path, input, authority));
  Future<void> _enqueue(
    String id,
    String method,
    String path,
    Map<String, dynamic> input,
    String authority,
  ) async {
    if (!['admin', 'portal'].contains(authority)) {
      throw ArgumentError('Invalid command authority');
    }
    final existing = await database.query(
      'association_queue',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (existing.isNotEmpty) {
      if (existing.first['account'] != account ||
          existing.first['path'] != path ||
          existing.first['method'] != method ||
          existing.first['authority'] != authority ||
          jsonEncode(
                await _open(
                  _queueContext(existing.first),
                  existing.first['value'] as String,
                ),
              ) !=
              jsonEncode(input)) {
        throw StateError('Operation identity changed');
      }
      return;
    }
    await database.insert('association_queue', {
      'id': id,
      'account': account,
      'method': method,
      'path': path,
      'authority': authority,
      'payload_version': 2,
      'value': await _seal(
        _queueContext({
          'id': id,
          'method': method,
          'path': path,
          'authority': authority,
          'payload_version': 2,
        }),
        input,
      ),
      'state': 'pending',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  String _queueContext(Map row) => row['payload_version'] == 2
      ? 'queue:v2:${jsonEncode([row['id'], row['method'], row['path'], row['authority']])}'
      : 'queue:${row['id']}';

  Future<List<Map<String, dynamic>>> queue({String authority = 'admin'}) =>
      _tracked(() => _queue(authority));
  Future<List<Map<String, dynamic>>> _queue(String authority) async {
    final rows = await database.query(
      'association_queue',
      where: 'account = ? AND authority = ?',
      whereArgs: [account, authority],
      orderBy: 'created_at,id',
    );
    return [
      for (final row in rows)
        {
          ...row,
          'input': await _open(_queueContext(row), row['value'] as String),
        },
    ];
  }

  Future<void> state(String id, String state, {String? error}) => database
      .update(
        'association_queue',
        {'state': state, 'error': error},
        where: 'account = ? AND id = ?',
        whereArgs: [account, id],
      )
      .then((_) {});
  Future<void> remove(String id) => database
      .delete(
        'association_queue',
        where: 'account = ? AND id = ?',
        whereArgs: [account, id],
      )
      .then((_) {});
  Future<void> close() async {
    closing = true;
    await Future.wait(
      _pending.toList().map(
        (future) =>
            future.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      ),
    );
    await database.close();
  }
}
