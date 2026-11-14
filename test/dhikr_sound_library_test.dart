import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
