import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:crypto/crypto.dart';

import '../../prayer/data/adhan_library.dart';
import '../../prayer/data/prayer_alert.dart';
import '../../progress/data/khatma_reader_preferences.dart';
import '../../quran/data/quran_sync.dart';
import 'haq_backup.dart';
import 'account_recordings.dart';

/// Uses a separate stream so older clients cannot delete settings they do not
/// know about when they synchronize their Quran data.
class AccountSettingsSync {
  AccountSettingsSync(
    this.account, {
    required this.onRestored,
    this.beforeRestore,
    this.createAdhanLibrary = AdhanLibrary.new,
  }) {
    account.syncSettings = _syncNow;
    account.addListener(_accountChanged);
    _accountChanged();
  }

  final QuranAccount account;
  final Future<void> Function() onRestored;
  final Future<void> Function()? beforeRestore;
  final AdhanLibrary Function() createAdhanLibrary;
  Timer? _poll;
  Future<void>? _running;
  String? _sessionToken;
  DateTime? _lastPull;
  bool _disposed = false;
  Future<void> _syncNow() => sync(force: true);
  static const _portableOwnerKey = 'account.settings.portableOwner.v1';
  static const _portableKeys = {
    'settings:theme.mode': 'appearance.mode',
    'settings:theme.darkStyle': 'appearance.darkStyle',
    'settings:theme.font': 'appearance.font',
    'settings:theme.fontScale': 'appearance.fontScale',
    'settings:theme.color': 'appearance.color',
    'settings:theme.moreLayout': 'appearance.moreLayout',
    'settings:theme.timed': 'appearance.timed',
    'settings:theme.dayStart': 'appearance.dayStart',
    'settings:theme.nightStart': 'appearance.nightStart',
    'settings:locale': 'app.language.v1',
    'settings:contentLocale': 'app.content.language.v2',
    'settings:quranAudio': 'quran.audio.v1',
  };

  void _accountChanged() {
    final token = account.profile == null ? null : account.token;
    if (token == _sessionToken) return;
    _sessionToken = token;
    _lastPull = null;
    _poll?.cancel();
    if (token == null) {
      unawaited(account.controller.preferences?.remove(_portableOwnerKey));
      return;
    }
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(sync());
    });
    unawaited(sync(force: true));
  }

  Future<void> sync({bool force = false}) async {
    if (_disposed || account.maintenance || _sessionToken == null) return;
    final requestedToken = account.token;
    while (_running != null) {
      await _running;
      if (!force ||
          _disposed ||
          account.maintenance ||
          requestedToken != account.token) {
        return;
      }
    }
    final owner = account.profile?['id'];
    final token = account.token;
    if (owner == null || token == null) return;
    final task = _exchange(owner, token, force: force);
    _running = task;
    try {
      await task;
    } finally {
      if (identical(_running, task)) _running = null;
    }
  }

  Future<void> _exchange(
    Object owner,
    String token, {
    required bool force,
  }) async {
    final prefs = account.controller.preferences!;
    final scope = 'account.$owner';
    final cacheKey = 'account.settings.sync.v1.$scope';
    final portableBaselineKey = '$cacheKey.portableBaseline';
    final keys = {
      for (final pair in HaqBackup.settingsKeys(scope).entries)
        'settings:${pair.key == 'app' ? 'reminders' : pair.key}': pair.value,
      'settings:khatma': KhatmaReaderPreferences.storageKey(scope),
      'settings:quranPlayback': 'quran.audio.v1.progress.quran.state.v1.$scope',
      ..._portableKeys,
    };
    Map<String, dynamic> snapshot() => {
      for (final pair in keys.entries)
        if (prefs.containsKey(pair.value)) pair.key: prefs.get(pair.value),
    };
    bool current() =>
        !_disposed &&
        !account.maintenance &&
        account.profile?['id'] == owner &&
        account.token == token;
    bool same(Object? first, Object? second) =>
        jsonEncode(first) == jsonEncode(second);

    try {
      final local = snapshot();
      final saved = jsonDecode(prefs.getString(cacheKey) ?? '{}') as Map;
      final baseline = Map<String, dynamic>.from(
        saved['baseline'] as Map? ?? {},
      );
      final ledger = QuranSyncLedger(
        stored: (saved['ledger'] as Map?)?.cast<String, dynamic>(),
      );
      final firstPull = !saved.containsKey('baseline');
      final portableOwnerChanged = prefs.getString(_portableOwnerKey) != scope;
      if (portableOwnerChanged) {
        await prefs.setString(
          portableBaselineKey,
          jsonEncode({
            for (final key in _portableKeys.keys)
              if (local.containsKey(key)) key: local[key],
          }),
        );
        if (!current()) return;
        await prefs.setString(_portableOwnerKey, scope);
      }
      final portableBaseline =
          jsonDecode(prefs.getString(portableBaselineKey) ?? '{}') as Map;
      if (!firstPull) {
        for (final key in keys.keys) {
          final previous =
              _portableKeys.containsKey(key) &&
                  prefs.containsKey(portableBaselineKey)
              ? portableBaseline[key]
              : baseline[key];
          if (!same(local[key], previous)) {
            final pending = ledger.pending[key] as Map?;
            final deleted = !local.containsKey(key);
            if (pending == null ||
                pending['deleted'] != deleted ||
                !same(pending['value'], local[key])) {
              ledger.change(key, local[key], deleted: deleted);
            }
          }
        }
      }
      if (!force &&
          !firstPull &&
          ledger.pending.isEmpty &&
          _lastPull != null &&
          DateTime.now().difference(_lastPull!) < const Duration(minutes: 1)) {
        return;
      }

      Future<void> exchange() async {
        final operations = ledger.pending.values
            .map((op) => Map<String, dynamic>.from(op as Map))
            .toList();
        final result = await account.dio.post<Map<String, dynamic>>(
          '/religious/account/settings/sync',
          data: {'operations': operations},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
        if (!current()) return;
        ledger.accept(
          (result.data!['data'] as Map).cast<String, dynamic>(),
          operations,
        );
      }

      // Persist operation IDs before the request, including for uncertain
      // responses where the server may already have applied the operation.
      Future<void> save(Map<String, dynamic> checkpoint) async {
        if (!await prefs.setString(
          cacheKey,
          jsonEncode({'baseline': checkpoint, 'ledger': ledger.toJson()}),
        )) {
          throw StateError('Could not save the account settings checkpoint');
        }
      }

      if (!firstPull) await save(local);
      if (!current()) return;
      await exchange();
      if (!current()) return;
      if (firstPull) {
        ledger.mergeGuest({
          for (final pair in local.entries)
            if (!_portableKeys.containsKey(pair.key) ||
                !same(pair.value, portableBaseline[pair.key]))
              pair.key: pair.value,
        });
        await save(local);
        if (!current()) return;
        if (ledger.pending.isNotEmpty) await exchange();
      }
      if (!current()) return;
      var restoredRecordings = await _syncRecordings(scope, token, current);
      if (current() && (Platform.isAndroid || Platform.isIOS)) {
        try {
          restoredRecordings =
              await AccountRecordings.sync(
                account.dio,
                scope,
                token,
                current,
                supportsDhikr: Platform.isAndroid,
              ) ||
              restoredRecordings;
        } catch (_) {
          // Keep the recording outbox independent of the settings checkpoint.
        }
      }
      if (!current()) return;
      final remote = ledger.visible;
      if (remote['settings:theme.fontScale'] case final num scale) {
        remote['settings:theme.fontScale'] = scale.toDouble();
      }
      await beforeRestore?.call();
      if (!current()) return;
      final checkpoint = {...local};
      var restored = restoredRecordings;
      for (final pair in keys.entries) {
        if (!current()) return;
        final key = pair.key;
        if (_portableKeys.containsKey(key) && !ledger.server.containsKey(key)) {
          continue;
        }
        if (!same(prefs.get(pair.value), local[key]) ||
            same(remote[key], local[key])) {
          continue;
        }
        final value = remote[key];
        final success = switch (value) {
          String value => await prefs.setString(pair.value, value),
          bool value => await prefs.setBool(pair.value, value),
          int value => await prefs.setInt(pair.value, value),
          double value => await prefs.setDouble(pair.value, value),
          null => await prefs.remove(pair.value),
          _ => false,
        };
        if (!success) continue;
        restored = true;
        if (value == null) {
          checkpoint.remove(key);
        } else {
          checkpoint[key] = value;
        }
      }
      if (!current()) return;
      await save(checkpoint);
      if (current()) await prefs.remove(portableBaselineKey);
      _lastPull = DateTime.now();
      if (restored && current()) await onRestored();
    } catch (_) {
      // The scoped preferences and queued operations survive offline retries.
    }
  }

  Future<bool> _syncRecordings(
    String scope,
    String token,
    bool Function() current,
  ) async {
    const path = '/religious/account/adhan-recordings';
    final headers = {'Authorization': 'Bearer $token'};
    final library = createAdhanLibrary();
    var restored = false;
    try {
      final response = await account.dio.get<Map<String, dynamic>>(
        path,
        options: Options(headers: headers),
      );
      if (!current()) return false;
      final remote = <String, Map>{
        for (final row in (response.data!['data'] as List).cast<Map>())
          row['id'] as String: row,
      };
      final local = {
        for (final voice in CustomAdhanRegistry.forScope(
          account.controller.preferences!,
          scope,
        ))
          voice.id: voice,
      };
      for (final voice in local.values) {
        if (!current()) break;
        if (remote.containsKey(voice.id)) continue;
        final File file;
        try {
          file = await library.recordingFile(voice);
        } on FormatException {
          continue;
        }
        if (!current()) break;
        await account.dio.post(
          path,
          data: FormData.fromMap({
            'name': voice.name,
            'recording': await MultipartFile.fromFile(
              file.path,
              filename: '${voice.id}.mp3',
            ),
          }),
          options: Options(headers: headers),
        );
      }
      for (final entry in remote.entries) {
        if (!current()) break;
        final id = entry.key;
        final row = entry.value;
        if (local.containsKey(id)) {
          try {
            await library.recordingFile(local[id]!);
            continue;
          } on FormatException {
            // Restore a missing or invalid local copy.
          }
        }
        final digest = row['sha256'];
        final size = row['bytes'];
        final name = row['name'];
        if (digest is! String ||
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
            id != 'custom-${digest.substring(0, 32)}' ||
            size is! int ||
            size < 1000 ||
            size > AdhanLibrary.maxBytes ||
            name is! String ||
            name.trim().isEmpty ||
            name.length > 80) {
          continue;
        }
        final cancel = CancelToken();
        final audio = await account.dio.get<List<int>>(
          '$path/$id',
          cancelToken: cancel,
          options: Options(headers: headers, responseType: ResponseType.bytes),
          onReceiveProgress: (received, total) {
            if (!current() || received > size || total > size) {
              cancel.cancel();
            }
          },
        );
        final bytes = audio.data;
        if (!current()) break;
        if (bytes == null ||
            bytes.length != size ||
            sha256.convert(bytes).toString() != digest) {
          continue;
        }
        restored =
            await library.importRecording(name, bytes, scope: scope) != null ||
            restored;
      }
    } catch (_) {
      // Keep the local file for the next upload attempt.
    } finally {
      library.dispose();
    }
    return restored;
  }

  void dispose() {
    _disposed = true;
    _poll?.cancel();
    if (account.syncSettings == _syncNow) account.syncSettings = null;
    account.removeListener(_accountChanged);
  }
}
