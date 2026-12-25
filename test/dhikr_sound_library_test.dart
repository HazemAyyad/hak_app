import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/account/data/account_recordings.dart';
import 'package:haq_app/features/prayer/data/adhan_library.dart';
import 'package:haq_app/features/settings/data/dhikr_sound_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test.dhikr.sounds');
  late Directory root;
  late DhikrSoundLibrary library;
  final calls = <MethodCall>[];
  var failure = false;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('haq-dhikr-test-');
    library = DhikrSoundLibrary(
      channel,
      'account.42',
      directory: () async => root,
    );
    calls.clear();
    failure = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          expect((call.arguments as Map)['scope'], 'account.42');
          if (call.method == 'importDhikrSound') {
            expect(
              await File((call.arguments as Map)['path'] as String).exists(),
              true,
            );
            if (failure) throw PlatformException(code: 'invalid-audio');
            return {
              'id': 'test-recording-${calls.length}',
              'name': (call.arguments as Map)['name'],
            };
          }
          if (call.method == 'dhikrSoundLibrary') {
            return [
              {'id': 'one', 'name': 'My voice'},
              {'id': 'two', 'name': 'Second voice'},
            ];
          }
          if (call.method == 'dhikrSoundPreview') {
            return '${root.path}/selected.mp3';
          }
          if (call.method == 'removeDhikrSound') return true;
          if (call.method == 'dhikrRecitationPreview') {
            return ['${root.path}/one.mp3', '${root.path}/two.mp3'];
          }
          return null;
        });
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });
  XFile mp3() => XFile.fromData(
    Uint8List.fromList([0x49, 0x44, 0x33, ...List.filled(1500, 0)]),
    path: 'My voice.mp3',
    name: 'My voice.mp3',
  );
  test(
    'account recordings upload offline imports and restore with native IDs',
    () async {
      const scope = 'account.42';
      final scopeHash = sha256
          .convert(scope.codeUnits)
          .toString()
          .substring(0, 16);
      final prayer = 'reminder-$scopeHash-pn-current-fajr';
      final dhikr = 'dhikr-$scopeHash-${List.filled(32, 'a').join()}';
      final bytes = await mp3().readAsBytes();
      final source = await File('${root.path}/source.mp3').writeAsBytes(bytes);
      final remote = <String, Map<String, dynamic>>{};
      final restored = <String, String>{};
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              final id = options.path.split('/').last;
              Object? payload;
              switch (options.method) {
                case 'PUT':
                  final stream = options.data as Stream<List<int>>;
                  final body = await stream.expand((chunk) => chunk).toList();
                  expect(body, bytes);
                  remote[id] = {
                    ...options.queryParameters,
                    'id': id,
                    'bytes': body.length,
                  };
                case 'DELETE':
                  remote[id] = {'id': id, 'deleted': true};
                case 'GET':
                  payload = options.path == AccountRecordings.endpoint
                      ? {'data': remote.values.toList()}
                      : ResponseBody.fromBytes(bytes, 200);
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: payload,
                ),
              );
            },
          ),
        );
      addTearDown(() => dio.close());
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AdhanLibrary.bridge, (call) async {
        if (call.method == 'scope') return null;
        final args = call.arguments as Map;
        if (call.method.startsWith('remove')) {
          restored.remove(args['id']);
          return true;
        }
        final id = (args['restoreId'] ?? args['id']) as String;
        expect(await File(args['path'] as String).readAsBytes(), bytes);
        restored[id] = call.method;
        return id == prayer ? true : {'id': id, 'name': 'My voice'};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(AdhanLibrary.bridge, null),
      );
      final fresh = await root.createTemp('fresh-');
      await AccountRecordings.added(
        scope,
        prayer,
        source,
        name: 'Fajr',
        purpose: 'prayer',
        root: root,
      );
      await AccountRecordings.added(
        scope,
        dhikr,
        source,
        name: 'My voice',
        purpose: 'recitation',
        kind: 'morning',
        root: root,
      );
      await AccountRecordings.sync(dio, scope, 'token', () => true, root: root);
      expect(remote.keys, unorderedEquals([prayer, dhikr]));
      expect(
        await AccountRecordings.sync(
          dio,
          scope,
          'token',
          () => true,
          root: fresh,
        ),
        isTrue,
      );
      expect(restored, {
        prayer: 'preparePrayerReminder',
        dhikr: 'importDhikrSound',
      });
      await AccountRecordings.removed(scope, prayer, root: root);
      await AccountRecordings.sync(dio, scope, 'token', () => true, root: root);
      await AccountRecordings.sync(
        dio,
        scope,
        'token',
        () => true,
        root: fresh,
      );
      expect(restored.keys, [dhikr]);
    },
  );
  test(
    'imports several separate recordings, preserves names and removes staging files',
    () async {
      final first = await library.add(mp3());
      final second = await library.add(mp3());
      expect(first.name, 'My voice');
      expect(first.id, isNot(second.id));
      expect(await root.list().toList(), isEmpty);
      expect((await library.load()).map((r) => r.name), [
        'My voice',
        'Second voice',
      ]);
      expect((await library.preview('sleep', first.id)).scheme, 'file');
      expect((calls.last.arguments as Map)['id'], first.id);
      await library.remove(first.id);
    },
  );
  test(
    'invalid data never reaches native import and failed native imports leave no staging data',
    () async {
      await expectLater(
        library.add(XFile.fromData(Uint8List(1500), name: 'wrong.mp3')),
        throwsFormatException,
      );
      expect(calls, isEmpty);
      failure = true;
      await expectLater(library.add(mp3()), throwsA(isA<PlatformException>()));
      expect(await root.list().toList(), isEmpty);
    },
  );
  test(
    'full readings carry a separate category and group through import and queue preview',
    () async {
      library = DhikrSoundLibrary(
        channel,
        'account.42',
        reading: true,
        kind: 'sleep',
        directory: () async => root,
      );
      await library.add(mp3());
      final args = calls.single.arguments as Map;
      expect(args['purpose'], 'recitation');
      expect(args['kind'], 'sleep');
      expect(library.sizeLimit, 100 * 1024 * 1024);
      expect(await root.list().toList(), isEmpty);
      expect((await library.previewTracks('sleep', 'default')).length, 2);
    },
  );
  test(
    'downloaded readings verify source hashes before importing and clean temporary files',
    () async {
      final bytes = [0x49, 0x44, 0x33, ...List.filled(1500, 0)];
      final client = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response(
                requestOptions: options,
                data: ResponseBody.fromBytes(bytes, 200),
                statusCode: 200,
              ),
            ),
          ),
        );
      addTearDown(() => client.close(force: true));
      library = DhikrSoundLibrary(
        channel,
        'account.42',
        reading: true,
        kind: 'morning',
        directory: () async => root,
        downloader: client,
      );
      final row = {
        'url': 'https://example.test/reading.mp3',
        'title': 'قارئي',
        'bytes': bytes.length,
        'sha256': '0' * 64,
      };
      await expectLater(library.download(row), throwsFormatException);
      expect(calls, isEmpty);
      expect(await root.list().toList(), isEmpty);
      final recording = await library.download({
        ...row,
        'sha256': sha256.convert(bytes).toString(),
      });
      expect(recording.name, 'قارئي');
      expect((calls.single.arguments as Map)['purpose'], 'recitation');
      expect(await root.list().toList(), isEmpty);
    },
  );
}
