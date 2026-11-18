import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_repository.dart'
    show associationNetworkError;
import '../../admin/data/association_store.dart';
import '../../quran/data/quran_sync.dart' show operationId;

class AssociationPortalRepository {
  AssociationPortalRepository(this.session, this.store);
  final AppSession session;
  final AssociationStore store;
  bool get current =>
      !store.closing &&
      session.verified &&
      '${session.profile?['id']}' == store.account &&
      session.areas.isNotEmpty;

  Future<void> syncReceipts() async {
    if (!current) return;
    final blocked = <String>{};
    for (final row in await store.queue(authority: 'portal')) {
      if (!current) break;
      final dependency = '${row['path']}';
      if (row['state'] == 'conflict') {
        blocked.add(dependency);
        continue;
      }
      if (blocked.contains(dependency)) continue;
      try {
        await session.associationRequest(
          row['method'] as String,
          row['path'] as String,
          data: row['input'],
        );
        if (!current) break;
        await store.remove(row['id'] as String);
      } catch (error) {
        if (associationNetworkError(error)) break;
        await store.state(
          row['id'] as String,
          'conflict',
          error: error is DioException
              ? '${error.response?.statusCode}'
              : 'session_changed',
        );
        blocked.add(dependency);
      }
    }
  }

  Future<Map<String, dynamic>> acknowledge(int notification, String action) =>
      command('POST', 'inbox/$notification/acknowledge', {'action': action});

  Future<Map<String, dynamic>> command(
    String method,
    String path,
    Map<String, dynamic> payload,
  ) async {
    if (!current) throw StateError('Session changed');
    final id = operationId();
    final input = {...payload, 'operation_id': id};
    await store.enqueue(id, method, path, input, authority: 'portal');
    try {
      final data = await session.associationRequest(method, path, data: input);
      if (!current) throw StateError('Session changed');
      await store.remove(id);
      return data;
    } catch (error) {
      if (associationNetworkError(error)) return {'queued': true};
      await store.state(
        id,
        'conflict',
        error: error is DioException
            ? '${error.response?.statusCode}'
            : 'session_changed',
      );
      rethrow;
    }
  }

  Future<Map<String, dynamic>> read(String path) async {
    if (!current) throw StateError('Session changed');
    try {
      final data = await session.associationRequest('GET', path);
      if (!current) throw StateError('Session changed');
      await store.cache('portal:$path', data);
      return data;
    } catch (error) {
      if (current && associationNetworkError(error)) {
        final data = await store.cached('portal:$path');
        if (data != null) return data;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> send(
    int form,
    Map<String, dynamic> payload,
  ) async {
    if (!current) throw StateError('Session changed');
    var input = {...payload, 'operation_id': operationId()};
    if (payload['final'] == true) {
      final pending = await store.cached('portal:final:$form');
      if (pending != null) {
        input = Map<String, dynamic>.from(pending['input'] as Map);
      } else {
        await store.cache('portal:final:$form', {'input': input});
      }
    }
    late Map<String, dynamic> data;
    try {
      data = await session.associationRequest(
        'POST',
        'forms/$form/submit',
        data: input,
      );
    } on DioException catch (error) {
      if ([409, 422].contains(error.response?.statusCode)) {
        await store.database.delete(
          'association_cache',
          where: 'account = ? AND name = ?',
          whereArgs: [store.account, 'portal:final:$form'],
        );
      }
      rethrow;
    }
    if (!current) throw StateError('Session changed');
    final previous = await store.cached('portal:forms/$form');
    if (previous != null) {
      await store.cache('portal:forms/$form', {
        ...previous,
        'submission': data['submission'],
      });
    }
    await store.database.delete(
      'association_cache',
      where: 'account = ? AND name IN (?,?)',
      whereArgs: [store.account, 'portal:final:$form', 'portal:draft:$form'],
    );
    return data;
  }

  Future<String?> upload(
    int form,
    String field,
    XFile file, {
    String? startPath,
  }) async {
    final bytes = await file.length();
    final hash = await sha256.bind(file.openRead()).first;
    final key =
        'portal:transfer:${startPath ?? form}:$field:${sha256.convert(utf8.encode('${file.name}|$bytes|$hash'))}';
    final saved = await store.cached(key);
    final id = saved?['id'] as String? ?? operationId();
    await store.cache(key, {'id': id});
    var state = await session.associationRequest(
      'POST',
      startPath ?? 'forms/$form/transfers',
      data: {
        'id': id,
        'field': field,
        'name': file.name,
        'bytes': bytes,
        'sha256': '$hash',
      },
    );
    if (state['status'] == 'uploading') {
      final size = state['chunk_bytes'] as int;
      for (var part = state['next_part'] as int; part * size < bytes; part++) {
        if (!current) throw StateError('Session changed');
        final offset = part * size;
        final end = (offset + size).clamp(0, bytes);
        // Keep each multipart body bounded; no whole-file read into memory.
        final dio = FormData.fromMap({
          'file': MultipartFile.fromStream(
            () => file.openRead(offset, end),
            end - offset,
            filename: 'part',
          ),
        });
        state = await session.associationRequest(
          'POST',
          'transfers/$id/parts/$part',
          data: dio,
        );
      }
    }
    if (state['status'] != 'complete') {
      state = await session.associationRequest('POST', 'transfers/$id/finish');
    }
    for (
      var attempt = 0;
      state['status'] != 'complete' && attempt < 120;
      attempt++
    ) {
      if (state['status'] == 'failed' || !current) {
        throw StateError('Attachment processing failed');
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      state = await session.associationRequest('GET', 'transfers/$id');
    }
    if (state['status'] != 'complete') {
      throw StateError('Attachment processing pending');
    }
    return '${state['upload']['url']}';
  }
}
