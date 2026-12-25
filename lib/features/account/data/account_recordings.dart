import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import '../../prayer/data/adhan_library.dart';
import '../../settings/data/dhikr_sound_library.dart';

/// Keeps original MP3s in a durable outbox until the server acknowledges them.
class AccountRecordings {
  static const endpoint = '/religious/account/recordings';

  static bool _valid(String scope, String id) {
    if (!RegExp(r'^account\.[0-9]+$').hasMatch(scope)) return false;
    final owner = sha256
        .convert(utf8.encode(scope))
        .toString()
        .substring(0, 16);
    return RegExp(
      '^(?:dhikr-$owner-[0-9a-f]{32}|reminder-$owner-[a-z-]+)\$',
    ).hasMatch(id);
  }

  static Future<Directory> _folder(String scope, [Directory? root]) async {
    final support = root ?? await getApplicationSupportDirectory();
    return Directory(
      '${support.path}/account-recordings/$scope',
    ).create(recursive: true);
  }

  static Future<void> _write(File file, Object data) async {
    final temp = File('${file.path}.part');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(file.path);
  }

  static Future<void> added(
    String scope,
    String id,
    File source, {
    required String name,
    required String purpose,
    String? kind,
    Directory? root,
  }) async {
    if (!_valid(scope, id)) return;
    final dir = await _folder(scope, root);
    final digest = (await sha256.bind(source.openRead()).first).toString();
    final blob = File('${dir.path}/$id-$digest.mp3');
    await source.copy('${blob.path}.part');
    await File('${blob.path}.part').rename(blob.path);
    await _write(File('${dir.path}/$id.pending.json'), {
      'id': id,
      'name': name,
      'purpose': purpose,
      if (kind != null) 'kind': kind,
      'sha256': digest,
    });
  }

  static Future<void> removed(
    String scope,
    String id, {
    Directory? root,
  }) async {
    if (!_valid(scope, id)) return;
    final dir = await _folder(scope, root);
    await _write(File('${dir.path}/$id.pending.json'), {
      'id': id,
      'deleted': true,
    });
  }

  static Future<bool> sync(
    Dio dio,
    String scope,
    String token,
    bool Function() current, {
    Directory? root,
    bool supportsDhikr = true,
  }) async {
    var changed = false;
    final headers = {'Authorization': 'Bearer $token'};
    final directory = await _folder(scope, root);
    final channel = AdhanLibrary.bridge;
    await for (final pending in directory.list()) {
      if (!current()) return changed;
      if (pending is! File || !pending.path.endsWith('.pending.json')) continue;
      final raw = await pending.readAsString();
      final row = jsonDecode(raw) as Map<String, dynamic>;
      final id = row.remove('id') as String;
      if (!_valid(scope, id)) continue;
      final receipt = File('${directory.path}/$id.applied.json');
      File? sentBlob;
      if (row['deleted'] == true) {
        await dio.delete('$endpoint/$id', options: Options(headers: headers));
      } else {
        final blob = File('${directory.path}/$id-${row['sha256']}.mp3');
        sentBlob = blob;
        await dio.put(
          '$endpoint/$id',
          queryParameters: row,
          data: blob.openRead(),
          options: Options(
            contentType: 'application/octet-stream',
            headers: {...headers, 'Content-Length': await blob.length()},
          ),
        );
      }
      if (!current()) return changed;
      if (await pending.readAsString() == raw) {
        await _write(receipt, row['deleted'] == true ? true : row['sha256']!);
        if (await pending.readAsString() == raw) {
          await pending.delete();
          if (sentBlob != null && await sentBlob.exists())
            await sentBlob.delete();
        }
      }
    }

    final response = await dio.get<Map<String, dynamic>>(
      endpoint,
      options: Options(headers: headers),
    );
    final rows = (response.data!['data'] as List).cast<Map>();
    if (rows.isNotEmpty && current()) {
      await channel.invokeMethod<void>('scope', scope);
    }
    for (final row in rows) {
      if (!current()) break;
      final id = row['id'];
      if (id is! String || !_valid(scope, id)) continue;
      if (await File('${directory.path}/$id.pending.json').exists()) continue;
      final receipt = File('${directory.path}/$id.applied.json');
      final value = row['deleted'] == true ? true : row['sha256'];
      if (await receipt.exists() &&
          await receipt.readAsString() == jsonEncode(value))
        continue;
      final prayer = id.startsWith('reminder-');
      if (!prayer && !supportsDhikr) continue;
      try {
        if (row['deleted'] == true) {
          final removed = await channel.invokeMethod<bool>(
            prayer ? 'removePrayerReminder' : 'removeDhikrSound',
            {'id': id, if (!prayer) 'scope': scope},
          );
          if (removed != true) continue;
        } else {
          final size = row['bytes'];
          final limit = prayer
              ? 4 * 1024 * 1024
              : row['purpose'] == 'recitation'
              ? 100 * 1024 * 1024
              : 20 * 1024 * 1024;
          if (size is! int ||
              size < 1000 ||
              size > limit ||
              value is! String ||
              !RegExp(r'^[0-9a-f]{64}$').hasMatch(value))
            continue;
          final temp = await directory.createTemp('restore-');
          try {
            final file = File('${temp.path}/recording.mp3');
            final download = await dio.get<ResponseBody>(
              '$endpoint/$id',
              options: Options(
                headers: headers,
                responseType: ResponseType.stream,
              ),
            );
            var received = 0;
            final sink = file.openWrite();
            try {
              await sink.addStream(
                download.data!.stream.map((chunk) {
                  received += chunk.length;
                  if (received > size || !current()) {
                    throw const FormatException('Invalid recording download');
                  }
                  return chunk;
                }),
              );
            } finally {
              await sink.close();
            }
            if (received != size ||
                (await sha256.bind(file.openRead()).first).toString() !=
                    value ||
                !current() ||
                await File('${directory.path}/$id.pending.json').exists())
              continue;
            if (prayer) {
              if (await channel.invokeMethod<bool>('preparePrayerReminder', {
                    'id': id,
                    'path': file.path,
                  }) !=
                  true)
                continue;
            } else {
              final library = DhikrSoundLibrary(
                channel,
                scope,
                directory: root == null ? null : () async => root,
                reading: row['purpose'] == 'recitation',
                kind: row['kind'] as String?,
              );
              final restored = await library.add(
                XFile(file.path),
                displayName: row['name'] as String,
                restoreId: id,
              );
              if (restored.id != id) continue;
            }
          } finally {
            await temp.delete(recursive: true);
          }
        }
        if (current()) {
          await _write(receipt, value!);
          changed = true;
        }
      } catch (_) {
        // An unavailable native library can be retried at the next sync.
      }
    }
    return changed;
  }
}
