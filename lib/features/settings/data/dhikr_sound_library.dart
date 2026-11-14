import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'package:file_selector/file_selector.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class DhikrRecording {
  const DhikrRecording(this.id, this.name);
  final String id, name;
  factory DhikrRecording.fromMap(Map data) =>
      DhikrRecording(data['id'] as String, data['name'] as String);
}

/// Native copies own alarm playback; the selected document may move afterwards.
class DhikrSoundLibrary {
  DhikrSoundLibrary(this.channel, this.scope, {this.directory});
  final MethodChannel channel;
  final String scope;
  final Future<Directory> Function()? directory;
  static const maxBytes = 20 * 1024 * 1024;

  Future<List<DhikrRecording>> load() async =>
      (await channel.invokeListMethod<dynamic>('dhikrSoundLibrary', {
                'scope': scope,
              }) ??
              [])
          .map((row) => DhikrRecording.fromMap(row as Map))
          .toList();

  Future<DhikrRecording> add(XFile source, {String? displayName}) async {
    final size = await source.length();
    if (size < 1000 || size > maxBytes) throw const FormatException('size');
    final Uint8List bytes = await source.readAsBytes();
    if (bytes.length != size ||
        !((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
            (bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0))) {
      throw const FormatException('MP3');
    }
    final root = await (directory?.call() ?? getApplicationSupportDirectory());
    await root.create(recursive: true);
    final staging = await root.createTemp('dhikr-import-');
    final file = File('${staging.path}/recording.mp3');
    try {
      await file.writeAsBytes(bytes, flush: true);
      final name = (displayName ?? source.name)
          .replaceFirst(RegExp(r'\.mp3$', caseSensitive: false), '')
          .trim();
      final data = await channel
          .invokeMapMethod<String, dynamic>('importDhikrSound', {
            'scope': scope,
            'path': file.path,
            'name': name.isEmpty
                ? 'MP3'
                : name.substring(0, name.length.clamp(0, 80)),
          });
      if (data == null) throw const FormatException('import');
      return DhikrRecording.fromMap(data);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<Uri> preview(String kind, String id) async {
    final path = await channel.invokeMethod<String>('dhikrSoundPreview', {
      'scope': scope,
      'kind': kind,
      'id': id,
    });
    if (path == null) throw const FormatException('preview');
    return File(path).uri;
  }

  Future<void> remove(String id) async {
    if (await channel.invokeMethod<bool>('removeDhikrSound', {
          'scope': scope,
          'id': id,
        }) !=
        true) {
      throw const FormatException('remove');
    }
  }

  Future<DhikrRecording> download(Map<String, dynamic> recording) async {
    final uri = Uri.parse(recording['url'] as String);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const FormatException('url');
    }
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    try {
      final response = await client.get<ResponseBody>(
        uri.toString(),
        options: Options(responseType: ResponseType.stream),
      );
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.data!.stream) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const FormatException('size');
        }
        bytes.add(chunk);
      }
      return await add(
        XFile.fromData(
          bytes.takeBytes(),
          name: '${recording['title']}.mp3',
          mimeType: 'audio/mpeg',
        ),
        displayName: recording['title'] as String,
      );
    } finally {
      client.close(force: true);
    }
  }
}
