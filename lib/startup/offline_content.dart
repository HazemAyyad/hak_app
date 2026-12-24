import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brotli/brotli.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../features/prayer/data/adhan_library.dart';
import '../features/prayer/data/prayer_alert.dart';

enum OfflinePack { mushaf, dhikr }

typedef _Recording = ({
  String name,
  Uri url,
  int size,
  String hash,
  String? bundledAsset,
});

class OfflineContent extends ChangeNotifier {
  OfflineContent._();
  static final instance = OfflineContent._();
  static const layoutAsset = 'assets/quran/mushaf-layout.qgz';
  // The CDN versions of these fonts differ from the pinned Mushaf layout.
  static const _bundledFontPages = {
    55,
    90,
    132,
    247,
    250,
    253,
    266,
    316,
    372,
    597,
  };
  final adhan = AdhanLibrary();
  final _http = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 40),
    ),
  );
  final _files = <OfflinePack, List<_Recording>>{};
  final _completed = <OfflinePack, int>{};
  final _busy = <OfflinePack>{};
  final failed = <OfflinePack>{};
  Future<void>? _initializing;
  late Directory _support;
  late final Future<Map<String, dynamic>> layout = _loadLayout();

  static Future<Map<String, dynamic>> _loadLayout() async {
    final data = await rootBundle.load(layoutAsset);
    return compute(
      _decodeLayout,
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  static Map<String, dynamic> _decodeLayout(Uint8List bytes) =>
      jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;

  Future<void> initialize() =>
      _initializing ??= _restore().catchError((Object error) {
        _initializing = null;
        throw error;
      });

  Future<void> _restore() async {
    _support = await getApplicationSupportDirectory();
    final fontSpecs = (await layout)['fonts'] as List;
    _files[OfflinePack.mushaf] = [
      for (final (index, spec) in fontSpecs.indexed)
        (
          name: 'p${index + 1}.ttf',
          url: Uri.https(
            'verses.quran.foundation',
            '/fonts/quran/hafs/v4/colrv1/ttf/p${index + 1}.ttf',
          ),
          size: spec[0] as int,
          hash: spec[1] as String,
          bundledAsset: _bundledFontPages.contains(index + 1)
              ? 'assets/quran/mushaf/font-${(index + 1).toString().padLeft(3, '0')}.qbr'
              : null,
        ),
    ];
    final manifest =
        jsonDecode(
              await rootBundle.loadString(
                'assets/prayer/reminders/dhikr-playlists.json',
              ),
            )
            as Map;
    _files[OfflinePack.dhikr] = [
      for (final row in (manifest['recordings'] as Map).entries)
        (
          name: '${row.key}.mp3',
          url: Uri.parse(row.value['source'] as String),
          size: row.value['bytes'] as int,
          hash: row.value['sha256'] as String,
          bundledAsset: null,
        ),
    ];
    for (final pack in OfflinePack.values) {
      _completed[pack] = _files[pack]!
          .where((item) => _installed(_file(pack, item.name), item.size))
          .fold<int>(0, (sum, item) => sum + item.size);
    }
    notifyListeners();
  }

  File _file(OfflinePack pack, String name) {
    final folder = switch (pack) {
      OfflinePack.mushaf => 'mushaf-fonts-v1',
      OfflinePack.dhikr => 'adhan/dhikr-recordings-v1',
    };
    return File('${_support.path}/$folder/$name');
  }

  bool _installed(File file, int size) =>
      file.existsSync() && file.lengthSync() == size;

  int bytes(OfflinePack pack) =>
      _files[pack]?.fold<int>(0, (sum, item) => sum + item.size) ?? 0;
  int completed(OfflinePack pack) => _completed[pack] ?? 0;
  bool ready(OfflinePack pack) =>
      bytes(pack) > 0 && completed(pack) == bytes(pack);
  bool busy(OfflinePack pack) => _busy.contains(pack);

  Future<Uint8List> font(int page) async {
    await initialize();
    final item = _files[OfflinePack.mushaf]![page - 1];
    final data = await _file(OfflinePack.mushaf, item.name).readAsBytes();
    _verify(data, item);
    return data;
  }

  void _verify(List<int> data, _Recording item) {
    if (data.length != item.size ||
        sha256.convert(data).toString() != item.hash) {
      throw const FormatException('Offline content integrity check failed');
    }
  }

  Future<List<int>> _loadRecording(_Recording item) async {
    if (item.bundledAsset case final asset?) {
      final bytes = await rootBundle.load(asset);
      return compute(
        brotli.decode,
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    }

    final cancel = CancelToken();
    final response = await _http.get<List<int>>(
      item.url.toString(),
      options: Options(responseType: ResponseType.bytes),
      cancelToken: cancel,
      onReceiveProgress: (received, total) {
        if (received > item.size || total > item.size) {
          cancel.cancel('Unexpected download size');
        }
      },
    );
    return response.data!;
  }

  Future<void> download(OfflinePack pack) async {
    if (!_busy.add(pack)) return;
    failed.remove(pack);
    notifyListeners();
    try {
      await initialize();
      final items = _files[pack]!;
      var cursor = 0;
      var hadError = false;
      Future<void> worker() async {
        while (cursor < items.length && !hadError) {
          final item = items[cursor++];
          final file = _file(pack, item.name);
          if (_installed(file, item.size)) continue;
          final temp = File('${file.path}.part');
          try {
            final data = await _loadRecording(item);
            _verify(data, item);
            await temp.parent.create(recursive: true);
            await temp.writeAsBytes(data, flush: true);
            await temp.rename(file.path);
            _completed[pack] = completed(pack) + item.size;
            notifyListeners();
          } catch (_) {
            hadError = true;
          } finally {
            if (await temp.exists()) await temp.delete();
          }
        }
      }

      await Future.wait(List.generate(4, (_) => worker()));
      if (hadError) failed.add(pack);
    } catch (_) {
      failed.add(pack);
    } finally {
      _busy.remove(pack);
      notifyListeners();
    }
  }

  Future<void> remove(OfflinePack pack) async {
    if (!_busy.add(pack)) return;
    try {
      await initialize();
      for (final item in _files[pack]!) {
        final file = _file(pack, item.name);
        if (!await file.exists()) continue;
        await file.delete();
      }
      failed.remove(pack);
    } catch (_) {
      failed.add(pack);
    } finally {
      _completed[pack] =
          _files[pack]
              ?.where((item) => _installed(_file(pack, item.name), item.size))
              .fold<int>(0, (sum, item) => sum + item.size) ??
          0;
      _busy.remove(pack);
      notifyListeners();
    }
  }

  Future<void> downloadVoices(Iterable<AdhanVoice> voices) async {
    for (final voice in voices) {
      await adhan.download(voice);
    }
  }
}
