import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import '../../account/data/app_session.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import 'association_store.dart';

bool associationNetworkError(Object error) =>
    error is DioException &&
    (error.response == null ||
        error.response!.statusCode == 429 ||
        (error.response!.statusCode ?? 0) >= 500);

class AssociationRepository extends ChangeNotifier {
  AssociationRepository(this.session, this.store);
  final AppSession session;
  final AssociationStore store;
  bool syncing = false;
  bool _closed = false;
  int pending = 0;
  String? syncError;
  bool get current =>
      !_closed &&
      !store.closing &&
      '${session.profile?['id']}' == store.account &&
      session.admin &&
      session.can('association.enter');

  Future<Map<String, dynamic>> read(String path, {bool cache = true}) async {
    if (!current) throw StateError('Staff session changed');
    try {
      final data = await session.adminRequest('GET', 'association/$path');
      if (!current) throw StateError('Staff session changed');
      if (cache) await store.cache(path, data);
      return data;
    } catch (error) {
      if (cache && current && associationNetworkError(error)) {
        final saved = await store.cached(path);
        if (saved != null) return saved;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> submit(
    String method,
    String path,
    Map<String, dynamic> input,
  ) async {
    if (!current) throw StateError('Staff session changed');
    final id = input['operation_id'] as String? ?? operationId();
    final data = {...input, 'operation_id': id};
    await store.enqueue(id, method, path, data);
    await refreshCount();
    try {
      final result = await session.adminRequest(
        method,
        'association/$path',
        data: data,
      );
      if (!current) throw StateError('Staff session changed');
      await store.remove(id);
      await refreshCount();
      return result;
    } catch (error) {
      if (associationNetworkError(error)) {
        return {'queued': true, 'operation_id': id};
      }
      await store.state(
        id,
        'conflict',
        error: error is DioException
            ? '${error.response?.statusCode}'
            : 'session_changed',
      );
      await refreshCount();
      rethrow;
    }
  }

  Future<void> refreshCount() async {
    pending = (await store.queue()).length;
    if (!_closed) notifyListeners();
  }

  Future<String> queueOnly(
    String method,
    String path,
    Map<String, dynamic> input,
  ) async {
    if (!current) throw StateError('Staff session changed');
    final id = input['operation_id'] as String? ?? operationId();
    await store.enqueue(id, method, path, {...input, 'operation_id': id});
    await refreshCount();
    return id;
  }

  String scanKey(String mode, String code) {
    var identity = code.trim();
    if (identity.startsWith('{')) {
      try {
        final parsed = jsonDecode(identity);
        if (parsed is Map && parsed['national_id'] is String) {
          identity = parsed['national_id'] as String;
        }
      } catch (_) {
        /* An invalid QR is still logged by the scan endpoint. */
      }
    }
    identity = identity.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final rune = match.group(0)!.runes.first;
      return '${rune >= 0x6F0 ? rune - 0x6F0 : rune - 0x660}';
    });
    return 'scan:$mode:${sha256.convert(utf8.encode(identity))}';
  }

  Future<Map<String, dynamic>> scan(String mode, String code) async {
    if (!current) throw StateError('Staff session changed');
    final key = scanKey(mode, code);
    try {
      final data = await session.adminRequest(
        'POST',
        'association/scan/$mode',
        data: {'code': code},
      );
      if (!current) throw StateError('Staff session changed');
      await store.cache(key, data);
      return data;
    } catch (error) {
      if (!associationNetworkError(error) || !current) rethrow;
      final saved = await store.cached(key);
      final data = saved == null
          ? <String, dynamic>{'result': 'not_cached', 'events': []}
          : {...saved, 'scan_id': null};
      if (saved != null && mode == 'delivery') {
        final person = data['beneficiary'] as Map?;
        final pending = {
          for (final row in await store.queue())
            if (row['path'] == 'confirm/attendance' &&
                row['state'] != 'conflict' &&
                (row['input'] as Map)['identity_hash'] ==
                    person?['identity_hash'])
              (row['input'] as Map)['invitation_id']:
                  (row['input'] as Map)['occurred_at'],
        };
        for (final invitation in data['events'] as List? ?? []) {
          final time = pending[invitation['id']];
          if (invitation['attended_at'] == null && time != null) {
            invitation['attended_at'] = time;
            invitation['_pending'] = true;
          }
        }
      }
      final result = saved == null
          ? 'not_cached'
          : (data['events'] as List? ?? []).isEmpty
          ? 'invalid'
          : 'ready';
      await queueOnly('POST', 'scans/offline/$mode', {
        'input_hash': '${sha256.convert(utf8.encode(code))}',
        'result': result,
        'beneficiary_id': (data['beneficiary'] as Map?)?['id'],
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
      });
      return {...data, 'result': result, '_offline': true};
    }
  }

  Future<int> prepareEvent(
    String mode,
    int event, {
    void Function(int)? onProgress,
  }) async {
    var page = 1, count = 0;
    do {
      final data = await read(
        'events/$event/participants/$mode?page=$page&q=',
        cache: false,
      );
      await store.cache('events/$event/participants/$mode?page=$page&q=', data);
      for (final raw in data['items'] as List) {
        final row = Map<String, dynamic>.from(raw as Map);
        final person = Map<String, dynamic>.from(
          row.remove('beneficiary') as Map,
        );
        final code = '${person['national_id']}';
        final old = await store.cached(scanKey(mode, code));
        final invitations = [
          for (final item in old?['events'] as List? ?? [])
            if ((item as Map)['event']['id'] != event) item,
          row,
        ];
        await store.cache(scanKey(mode, code), {
          'result': 'ready',
          'beneficiary': person,
          'events': invitations,
          'inactive_events': [],
        });
        count++;
      }
      onProgress?.call(count);
      if (data['has_more'] != true) break;
      page++;
    } while (current);
    return count;
  }

  Future<void> sync() async {
    if (syncing || !current) return;
    syncing = true;
    syncError = null;
    notifyListeners();
    try {
      final blocked = <String>{};
      for (final row in await store.queue()) {
        if (!current) break;
        final input = row['input'] as Map;
        final path = row['path'] as String;
        final dependency = input['invitation_id'] != null
            ? 'invitation:${input['invitation_id']}'
            : path.replaceFirst(RegExp(r'/action$'), '');
        if (row['state'] == 'conflict') {
          syncError = 'توجد عمليات تحتاج مراجعتك. تستمر مزامنة السجلات الأخرى.';
          blocked.add(dependency);
          continue;
        }
        if (blocked.contains(dependency)) continue;
        try {
          await session.adminRequest(
            row['method'] as String,
            'association/${row['path']}',
            data: row['input'],
          );
          if (!current) break;
          await store.remove(row['id'] as String);
        } catch (error) {
          if (!associationNetworkError(error)) {
            await store.state(
              row['id'] as String,
              'conflict',
              error: error is DioException
                  ? '${error.response?.statusCode}'
                  : 'session_changed',
            );
            syncError =
                'تعذّر اعتماد عملية معلقة. افتح طابور المزامنة لمراجعتها.';
            blocked.add(dependency);
            continue;
          }
          break;
        }
      }
    } finally {
      syncing = false;
      await refreshCount();
    }
  }

  Future<Map<String, dynamic>> upload(
    XFile file,
    String module,
    String field, {
    int? recordId,
    void Function(int, int)? onProgress,
  }) async {
    if (!current) throw StateError('Staff session changed');
    final length = await file.length();
    final digest = await sha256.bind(file.openRead()).first;
    final key =
        'transfer:${sha256.convert(utf8.encode('$module|$field|$recordId|${file.name}|$length|$digest'))}';
    var id = (await store.cached(key))?['id'] as String?;
    id ??= operationId();
    await store.cache(key, {'id': id});
    var state = await session.adminRequest(
      'POST',
      'association/transfers',
      data: {
        'id': id,
        'module': module,
        'field': field,
        'record_id': recordId,
        'name': file.name,
        'bytes': length,
        'sha256': '$digest',
      },
    );
    final size = (state['chunk_bytes'] as num).toInt();
    if (state['status'] == 'uploading') {
      for (
        var part = (state['next_part'] as num).toInt();
        part * size < length;
        part++
      ) {
        if (!current) throw StateError('Staff session changed');
        final start = part * size;
        final end = (start + size).clamp(0, length);
        state = await session.adminRequest(
          'POST',
          'association/transfers/$id/parts/$part',
          data: FormData.fromMap({
            'file': MultipartFile.fromStream(
              () => file.openRead(start, end),
              end - start,
              filename: 'part',
            ),
          }),
        );
        onProgress?.call(end, length);
      }
    }
    if (state['status'] != 'complete') {
      state = await session.adminRequest(
        'POST',
        'association/transfers/$id/finish',
      );
    }
    return state;
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
