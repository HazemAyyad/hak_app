import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:crypto/crypto.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import '../../admin/data/association_repository.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import 'association_chat_live.dart';
import 'association_portal_repository.dart';

class AssociationConversationsRepository {
  AssociationConversationsRepository(
    this.session,
    this.store, {
    this.administration,
  });
  final AppSession session;
  final AssociationStore store;
  final AssociationRepository? administration;
  bool get admin => administration != null;
  bool get current =>
      !store.closing &&
      '${session.profile?['id']}' == store.account &&
      (admin ? administration!.current : session.verified);
  late final live = AssociationChatLive(
    (method, data) => admin
        ? session.adminRequest(method, 'association/threads/live', data: data)
        : session.associationRequest(method, 'threads/live', data: data),
    () => current,
  );

  Future<Map<String, dynamic>> read(String path, {bool cache = true}) async {
    if (admin) return administration!.read(path, cache: cache);
    if (cache) return AssociationPortalRepository(session, store).read(path);
    if (!current) throw StateError('Session changed');
    return session.associationRequest('GET', path);
  }

  Future<Map<String, dynamic>> transient(
    String path,
    Map<String, dynamic> data,
  ) async {
    if (!current) throw StateError('Session changed');
    return admin
        ? session.adminRequest('POST', 'association/$path', data: data)
        : session.associationRequest('POST', path, data: data);
  }

  Future<Map<String, dynamic>> submit(
    String path,
    Map<String, dynamic> input,
  ) async {
    if (admin) return administration!.submit('POST', path, input);
    if (!current) throw StateError('Session changed');
    final id = input['operation_id'] as String? ?? operationId();
    final data = {...input, 'operation_id': id};
    await store.enqueue(id, 'POST', path, data, authority: 'portal');
    try {
      final result = await session.associationRequest('POST', path, data: data);
      if (!current) throw StateError('Session changed');
      await store.remove(id);
      return result;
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

  Future<void> sync() => admin
      ? administration!.sync()
      : AssociationPortalRepository(session, store).syncReceipts();
  Future<List<Map<String, dynamic>>> pending(int thread) async => [
    for (final row in await store.queue(authority: admin ? 'admin' : 'portal'))
      if (row['path'] == 'threads/$thread/messages') row,
  ];

  Future<Map<String, dynamic>> upload(
    XFile file,
    int thread,
    String module,
  ) async {
    if (admin) {
      var state = await administration!.upload(
        file,
        module,
        'attachment',
        recordId: thread,
      );
      return _wait(state);
    }
    final digest = await sha256.bind(file.openRead()).first;
    final bytes = await file.length();
    final key = 'thread:transfer:$thread:$digest:$bytes';
    final saved = await store.cached(key);
    final id = saved?['id'] as String? ?? operationId();
    await store.cache(key, {'id': id});
    var state = await transient('threads/$thread/transfers', {
      'id': id,
      'name': file.name,
      'bytes': bytes,
      'sha256': '$digest',
    });
    if (state['status'] == 'uploading') {
      final size = state['chunk_bytes'] as int;
      for (var part = state['next_part'] as int; part * size < bytes; part++) {
        if (!current) throw StateError('Session changed');
        final start = part * size;
        final end = (start + size).clamp(0, bytes);
        state = await session.associationRequest(
          'POST',
          'transfers/$id/parts/$part',
          data: FormData.fromMap({
            'file': MultipartFile.fromStream(
              () => file.openRead(start, end),
              end - start,
              filename: 'part',
            ),
          }),
        );
      }
    }
    if (state['status'] != 'complete') {
      state = await transient('transfers/$id/finish', {});
    }
    return _wait(state);
  }

  Future<Map<String, dynamic>> _wait(Map<String, dynamic> initial) async {
    var state = initial;
    for (
      var attempt = 0;
      state['status'] != 'complete' && attempt < 120;
      attempt++
    ) {
      if (!current || state['status'] == 'failed') {
        throw StateError('Attachment processing failed');
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      state = await read('transfers/${state['id']}', cache: false);
    }
    if (state['status'] != 'complete') {
      throw StateError('Attachment processing pending');
    }
    return Map<String, dynamic>.from(state['upload'] as Map);
  }
}
