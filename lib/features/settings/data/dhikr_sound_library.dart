import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../account/data/account_recordings.dart';

class DhikrRecording {
  const DhikrRecording(this.id, this.name);
  final String id, name;
  factory DhikrRecording.fromMap(Map data) =>
      DhikrRecording(data['id'] as String, data['name'] as String);
}

/// Native copies own alarm playback; the selected document may move afterwards.
class DhikrSoundLibrary {
  DhikrSoundLibrary(
    this.channel,
    this.scope, {
    this.directory,
    this.reading = false,
    this.kind,
    this.downloader,
  });
  final MethodChannel channel;
  final String scope;
  final bool reading;
  final String? kind;
  final Dio? downloader;
  Map<String, Object?> get identity => {
    'scope': scope,
    'purpose': reading ? 'recitation' : 'cue',
    'kind': kind,
  };
  int get sizeLimit => reading ? 100 * 1024 * 1024 : maxBytes;
  final Future<Directory> Function()? directory;
  static const maxBytes = 20 * 1024 * 1024;

  Future<List<DhikrRecording>> load() async =>
      (await channel.invokeListMethod<dynamic>('dhikrSoundLibrary', {
                ...identity,
              }) ??
              [])
          .map((row) => DhikrRecording.fromMap(row as Map))
          .toList();

  Future<DhikrRecording> add(
    XFile source, {
    String? displayName,
    String? restoreId,
    bool backup = true,
  }) async {
    final size = await source.length();
    if (size < 1000 || size > sizeLimit) throw const FormatException('size');
    final header = await source
        .openRead(0, 3)
        .fold<List<int>>([], (values, chunk) => values..addAll(chunk));
    if (header.length != 3 ||
        !((header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33) ||
            (header[0] == 0xff && (header[1] & 0xe0) == 0xe0))) {
      throw const FormatException('MP3');
    }
    final root = await (directory?.call() ?? getApplicationSupportDirectory());
    await root.create(recursive: true);
    final staging = await root.createTemp('dhikr-import-');
    final file = File('${staging.path}/recording.mp3');
    try {
      var written = 0;
      final sink = file.openWrite();
      try {
        await sink.addStream(
          source.openRead().map((chunk) {
            written += chunk.length;
            if (written > sizeLimit) throw const FormatException('size');
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (written != size) throw const FormatException('size');
      final name = (displayName ?? source.name)
          .replaceFirst(RegExp(r'\.mp3$', caseSensitive: false), '')
          .trim();
      final data = await channel
          .invokeMapMethod<String, dynamic>('importDhikrSound', {
            ...identity,
            'path': file.path,
            if (restoreId != null) 'restoreId': restoreId,
            'name': name.isEmpty
                ? 'MP3'
                : name.substring(0, name.length.clamp(0, 80)),
          });
      if (data == null) throw const FormatException('import');
      final recording = DhikrRecording.fromMap(data);
      if (backup && restoreId == null) {
        await AccountRecordings.added(
          scope,
          recording.id,
          file,
          name: recording.name,
          purpose: reading ? 'recitation' : 'cue',
          kind: reading ? kind : null,
        );
      }
      return recording;
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<Uri> preview(String kind, String id) async {
    final path = await channel.invokeMethod<String>('dhikrSoundPreview', {
      ...identity,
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
    await AccountRecordings.removed(scope, id);
  }

  Future<List<Uri>> previewTracks(String kind, String id) async {
    if (!reading) return [await preview(kind, id)];
    final paths = await channel.invokeListMethod<String>(
      'dhikrRecitationPreview',
      {...identity, 'kind': kind, 'id': id},
    );
    if (paths == null || paths.isEmpty) throw const FormatException('preview');
    return paths.map((path) => File(path).uri).toList();
  }

  Future<DhikrRecording> download(Map<String, dynamic> recording) async {
    final uri = Uri.parse(recording['url'] as String);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const FormatException('url');
    }
    final client =
        downloader ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 60),
          ),
        );
    Directory? staging;
    try {
      final response = await client.get<ResponseBody>(
        uri.toString(),
        options: Options(responseType: ResponseType.stream),
      );
      final root =
          await (directory?.call() ?? getApplicationSupportDirectory());
      await root.create(recursive: true);
      staging = await root.createTemp('dhikr-download-');
      final file = File('${staging.path}/reading.mp3');
      var written = 0;
      final sink = file.openWrite();
      try {
        await sink.addStream(
          response.data!.stream.map((chunk) {
            written += chunk.length;
            if (written > sizeLimit) throw const FormatException('size');
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (recording['bytes'] is int && written != recording['bytes']) {
        throw const FormatException('size');
      }
      if (recording['sha256'] is String &&
          (await sha256.bind(file.openRead()).first).toString() !=
              recording['sha256']) {
        throw const FormatException('checksum');
      }
      return await add(
        XFile(file.path),
        displayName: recording['title'] as String,
        backup: false,
      );
    } finally {
      if (downloader == null) client.close(force: true);
      if (staging != null) await staging.delete(recursive: true);
    }
  }
}
