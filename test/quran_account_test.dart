import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/features/account/data/account_settings_sync.dart';
import 'package:haq_app/features/prayer/data/adhan_library.dart';
import 'package:haq_app/features/prayer/data/prayer_alert.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart';
import 'quran_media_test.dart' show StubHttp;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'account restores saved prayer and reminder settings on a fresh install',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final stored = <String, dynamic>{};
      var revision = 0;
      final audio = [73, 68, 51, ...List.filled(1024, 0)];
      final hash = sha256.convert(audio).toString();
      final recordingId = 'custom-${hash.substring(0, 32)}';
      var recordingOnServer = false;
      final dio = Dio(BaseOptions(baseUrl: 'https://backend.test/api/v1'))
        ..httpClientAdapter = StubHttp((request) {
          expect(request.headers['Authorization'], 'Bearer test-token');
          Object payload;
          if (request.path.endsWith('/adhan-recordings')) {
            payload = [
              if (recordingOnServer)
                {
                  'id': recordingId,
                  'name': 'Custom adhan',
                  'sha256': hash,
                  'bytes': audio.length,
                },
            ];
          } else if (request.path.endsWith('/adhan-recordings/$recordingId')) {
            return ResponseBody.fromBytes(audio, 200);
          } else {
            expect(request.path, '/religious/account/settings/sync');
            final operations = (request.data as Map)['operations'] as List;
            for (final operation in operations) {
              stored[operation['key'] as String] = {
                'value': operation['value'],
                'deleted': operation['deleted'],
                'revision': ++revision,
              };
            }
            payload = {
              'entities': stored,
              'acknowledged': [for (final op in operations) op['id']],
              'conflicts': [],
            };
          }
          return ResponseBody.fromString(
            jsonEncode({'data': payload}),
            200,
            headers: {
              'content-type': ['application/json'],
            },
          );
        });

      Future<void> withInstall(
        Future<void> Function(SharedPreferences, AccountSettingsSync, Directory)
        action,
      ) async {
        final prefs = await SharedPreferences.getInstance();
        final directory = await Directory.systemTemp.createTemp('haq-settings');
        final controller = QuranController(
          preferences: prefs,
          accountFactory: (controller) => QuranAccount(controller, dio: dio),
        );
        controller.account
          ..profile = {'id': 42}
          ..token = 'test-token';
        final sync = AccountSettingsSync(
          controller.account,
          onRestored: () async {},
          createAdhanLibrary: () =>
              AdhanLibrary(directory: () async => directory),
        );
        try {
          await action(prefs, sync, directory);
        } finally {
          sync.dispose();
          controller.dispose();
          await directory.delete(recursive: true);
        }
      }

      const prayer = '{"notifications":true}';
      const reminders = '{"enabled":true,"morning":true}';
      await withInstall((prefs, sync, _) async {
        await sync.sync(force: true);
        await prefs.setString('prayer.config.v1.account.42', prayer);
        await prefs.setString('app.settings.v1.account.42', reminders);
        await prefs.setString('appearance.mode', 'dark');
        await prefs.setDouble('appearance.fontScale', 1.15);
        await prefs.setString('app.language.v1', 'tr');
        await sync.sync(force: true);
        expect(stored['settings:prayer']['value'], prayer);
        expect(stored['settings:reminders']['value'], reminders);
      });

      SharedPreferences.setMockInitialValues({});
      recordingOnServer = true;
      await withInstall((prefs, sync, directory) async {
        await sync.sync(force: true);
        expect(prefs.getString('prayer.config.v1.account.42'), prayer);
        expect(prefs.getString('app.settings.v1.account.42'), reminders);
        expect(prefs.getString('appearance.mode'), 'dark');
        expect(prefs.getDouble('appearance.fontScale'), 1.15);
        expect(prefs.getString('app.language.v1'), 'tr');
        expect(prefs.containsKey('app.settings.v1.guest'), isFalse);
        expect(
          CustomAdhanRegistry.forScope(prefs, 'account.42').single.id,
          recordingId,
        );
        expect(
          await File('${directory.path}/adhans/$recordingId.mp3').readAsBytes(),
          audio,
        );
      });
    },
  );
  test(
    'login merges guests once, honors server deletion and isolates logout/other accounts',
    () async {
      SharedPreferences.setMockInitialValues({
        'prayer.config.v1.guest': '{"alerts":{}}',
        'app.settings.v1.guest': '{"enabled":true}',
        'app.settings.v1.account.1': '{"enabled":false}',
      });
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final server = <int, Map<String, dynamic>>{
        1: {
          'favorite:2:2': {'deleted': true, 'value': null, 'revision': 2},
          'preferences': {
            'deleted': false,
            'value': {
              'mode': 'pages',
              'paper': 'ivory',
              'fontSize': 26,
              'font': 'uthmani',
              'tajweed': false,
            },
            'revision': 1,
          },
        },
        2: {},
      };
      var owner = 1, revision = 2;
      final dio = Dio(BaseOptions(baseUrl: 'https://backend.test/api/v1'))
        ..httpClientAdapter = StubHttp((request) {
          Map<String, dynamic> data;
          expect(request.uri.path, startsWith('/api/v1/'));
          if (request.uri.path.endsWith('/login')) {
            owner = (request.data as Map)['email'] == 'one@example.test'
                ? 1
                : 2;
            data = {
              'account': {
                'id': owner,
                'name': 'قارئ $owner',
                'email': 'reader$owner@example.test',
              },
              'token': 'token-$owner',
            };
          } else if (request.uri.path.endsWith('/logout')) {
            data = {'logged_out': true};
          } else {
            expect(request.headers['Authorization'], 'Bearer token-$owner');
            final ops = (request.data as Map)['operations'] as List;
            for (final op in ops) {
              server[owner]![op['key'] as String] = {
                'value': op['value'],
                'deleted': op['deleted'],
                'revision': ++revision,
              };
            }
            data = {
              'revision': revision,
              'entities': server[owner],
              'acknowledged': [for (final op in ops) op['id']],
              'conflicts': [],
            };
          }
          return ResponseBody.fromString(
            jsonEncode({'data': data}),
            200,
            headers: {
              'content-type': ['application/json'],
            },
          );
        });
      final repo = QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final controller = QuranController(
        initialRepository: repo,
        preferences: prefs,
        accountFactory: (c) => QuranAccount(c, dio: dio),
      );
      await controller.load();
      controller.toggleFavorite('2:2');
      controller.toggleFavorite('2:4');
      controller.setScriptFont(QuranScriptFont.lateef);
      controller.setShowTajweed(true);
      await controller.persist();
      await controller.account.authenticate(
        register: false,
        email: 'one@example.test',
        password: 'long-password',
      );
      expect(controller.account.error, isNull);
      expect(
        prefs.getString('prayer.config.v1.account.1'),
        prefs.getString('prayer.config.v1.guest'),
      );
      expect(prefs.getString('app.settings.v1.account.1'), '{"enabled":false}');
      expect(controller.mode, QuranReadingMode.pages);
      expect(controller.scriptFont, QuranScriptFont.uthmani);
      expect(controller.showTajweed, false);
      expect(controller.favorites.keys, ['2:4']);
      expect(prefs.getString('quran.state.v1'), contains('2:2'));
      controller.toggleBookmark('2:5');
      await controller.account.sync();
      expect(server[1]!['bookmark:2:5']['deleted'], isFalse);
      await controller.account.logout();
      expect(controller.scriptFont, QuranScriptFont.lateef);
      expect(controller.showTajweed, true);
      expect(controller.favorites.keys, ['2:2', '2:4']);
      expect(controller.bookmarks, isEmpty);
      await controller.account.authenticate(
        register: false,
        email: 'two@example.test',
        password: 'long-password',
        mergeGuest: false,
      );
      expect(controller.favorites, isEmpty);
      expect(prefs.getString('prayer.config.v1.account.2'), isNull);
      expect(prefs.getString('app.settings.v1.account.2'), isNull);
      expect(controller.bookmarks, isEmpty);
      expect(prefs.getString('quran.state.v1.account.1'), contains('2:5'));
      controller.dispose();
    },
  );
}
