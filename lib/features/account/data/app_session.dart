import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../quran/data/haq_api.dart';
import '../../quran/data/quran_sync.dart';

/// Aggregate session. Personal Quran synchronization keeps its original owner/token.
class AppSession extends ChangeNotifier {
  AppSession(this.religious, {Dio? dio, FlutterSecureStorage? storage})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: '$haqApiBase/v2',
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
            ),
          ),
      storage = storage ?? const FlutterSecureStorage();
  static const storageKey = 'haq.app.session.v1';
  final QuranAccount religious;
  final Dio dio;
  final FlutterSecureStorage storage;
  String? _token, _adminToken, _observedReligiousToken;
  Map<String, dynamic>? profile;
  bool verified = false,
      busy = false,
      _disposed = false,
      _listening = false,
      _handlingReligious = false;
  int _generation = 0;
  int sessionRevision = 0;
  DateTime? _adminExpires;
  String? error;
  Future<void> _writes = Future.value();
  Future<void>? _openingAdmin;
  Future<Map<String, dynamic>>? _deviceInfo;
  final permissions = <String>{};
  bool get admin =>
      verified &&
      profile?['admin_access'] == true &&
      permissions.contains('admin.enter');
  List<String> get areas => List<String>.from(profile?['areas'] as List? ?? []);
  bool get beneficiary => verified && profile?['beneficiary_access'] == true;

  Future<bool> verifyAssociationLocation(Map<String, dynamic> location) async {
    final token = _token, generation = _generation;
    if (!verified || token == null) return false;
    final wasBeneficiary = beneficiary;
    final Map<String, dynamic> result;
    try {
      result = await _request(
        'POST',
        '/account/association-location',
        token: token,
        data: location,
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (!_disposed &&
          generation == _generation &&
          token == _token &&
          data is Map &&
          data['message'] == 'association_country_not_allowed') {
        profile = {
          ...?profile,
          'beneficiary_access': false,
          'beneficiary_location_required': true,
        };
        _emit();
        return false;
      }
      rethrow;
    }
    if (_disposed || generation != _generation || token != _token) return false;
    profile = result;
    if (!wasBeneficiary && beneficiary) sessionRevision++;
    _emit();
    return beneficiary;
  }

  bool can(String permission) => admin && permissions.contains(permission);

  Future<Map<String, dynamic>> deviceInfo() => _deviceInfo ??=
      (() async {
        const key = 'haq.app.installation.v1';
        var id = await storage.read(key: key);
        if (id == null) {
          id = operationId();
          await storage.write(key: key, value: id);
        }
        final platform = kIsWeb
            ? 'web'
            : defaultTargetPlatform.name.toLowerCase();
        return <String, dynamic>{
          'installation_id': id,
          'platform': platform,
          'label': 'Haq $platform',
        };
      })().catchError((Object error) {
        _deviceInfo = null;
        throw error;
      });

  Future<Map<String, dynamic>> registerDevice({
    String? fcmToken,
    bool clearPush = false,
    bool? nativeVoice,
    String? voipToken,
  }) async {
    if (!verified || _token == null) throw StateError('Session changed');
    return associationRequest(
      'POST',
      'devices',
      data: {
        ...await deviceInfo(),
        if (clearPush || fcmToken != null) 'fcm_token': fcmToken,
        if (nativeVoice != null || clearPush)
          'native_voice': clearPush ? false : nativeVoice,
        if (voipToken != null || clearPush)
          'voip_token': clearPush ? null : voipToken,
      },
    );
  }

  Future<void> heartbeat() async {
    if (!verified || _token == null) return;
    try {
      await associationRequest('POST', 'heartbeat');
    } catch (_) {
      /* Retried while the app is active. */
    }
  }

  Future<void> _store(String? value) {
    final next = _writes
        .catchError((Object _) {})
        .then(
          (_) => value == null
              ? storage.delete(key: storageKey)
              : storage.write(key: storageKey, value: value),
        );
    _writes = next;
    return next;
  }

  Future<void> initialize() async {
    if (_listening) return;
    _listening = true;
    religious.addListener(_religiousChanged);
    final generation = _generation;
    try {
      final saved = await storage.read(key: storageKey);
      if (_disposed || generation != _generation) return;
      if (saved != null) {
        final data = jsonDecode(saved) as Map;
        _token = data['token'] as String;
        profile = Map<String, dynamic>.from(data['account'] as Map);
        await refresh();
      }
    } catch (_) {
      /* Offline public/local content remains available. */
    }
    if (_disposed || generation != _generation) return;
    _religiousChanged();
  }

  void _religiousChanged() {
    if (_disposed || _handlingReligious || busy) return;
    final token = religious.token;
    if (token == _observedReligiousToken) return;
    final old = _observedReligiousToken;
    _observedReligiousToken = token;
    if (token == null &&
        old != null &&
        profile?['religious_account_id'] != null) {
      unawaited(logout(includeReligious: false));
    } else if (token != null && profile == null) {
      unawaited(_exchange(token));
    }
  }

  Future<void> _exchange(String religiousToken) async {
    final generation = _generation;
    try {
      final data = await _request(
        'POST',
        '/account/exchange',
        token: religiousToken,
        data: {'device': await deviceInfo()},
      );
      if (_disposed ||
          generation != _generation ||
          religious.token != religiousToken) {
        return;
      }
      await _accept(data, generation);
    } catch (_) {
      /* Existing v1 accounts keep working against an older server. */
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    String? token,
    Object? data,
    Duration? timeout,
  }) async {
    final response = await dio.request<Map<String, dynamic>>(
      path,
      data: data,
      options: Options(
        method: method,
        receiveTimeout: timeout,
        sendTimeout: timeout,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ),
    );
    final result = response.data!['data'];
    return result is List
        ? {'items': result}
        : Map<String, dynamic>.from(result as Map);
  }

  Future<void> _accept(Map<String, dynamic> data, int generation) async {
    final token = data['token'] as String;
    final account = Map<String, dynamic>.from(data['account'] as Map);
    await _store(jsonEncode({'token': token, 'account': account}));
    if (_disposed || generation != _generation) return;
    _token = token;
    profile = account;
    verified = true;
    permissions
      ..clear()
      ..addAll(List<String>.from(account['permissions'] as List? ?? []));
    sessionRevision++;
    _emit();
  }

  Future<Map<String, dynamic>> appleRequest(
    String method,
    String action, {
    bool authenticated = false,
    Map<String, dynamic>? payload,
  }) async {
    final token = _token;
    final generation = _generation;
    if (authenticated && (!beneficiary || token == null)) {
      throw StateError('Beneficiary session required');
    }
    final result = await _request(
      method,
      '/account/apple$action',
      token: authenticated ? token : null,
      data: payload,
    );
    if (_disposed || generation != _generation) {
      throw StateError('Session changed');
    }
    return result;
  }

  Future<bool> loginWithApple(
    String code,
    String nonce, {
    required bool mergeGuest,
  }) async {
    if (busy || profile != null || religious.profile != null) return false;
    busy = true;
    error = null;
    final generation = ++_generation;
    _emit();
    try {
      final data = await _request(
        'POST',
        '/account/apple/login',
        data: {'code': code, 'nonce': nonce, 'device': await deviceInfo()},
      );
      if (_disposed || generation != _generation) return false;
      _handlingReligious = true;
      try {
        if (data['religious_session'] case final Map session) {
          await religious.acceptSession(
            Map<String, dynamic>.from(session),
            guest: religious.entities(),
            mergeGuest: mergeGuest,
          );
        }
        _observedReligiousToken = religious.token;
      } finally {
        _handlingReligious = false;
      }
      if (_disposed || generation != _generation) return false;
      await _accept(data, generation);
      return verified && generation == _generation;
    } finally {
      if (generation == _generation) {
        busy = false;
        _emit();
      }
    }
  }

  Future<bool> login(
    String email,
    String password, {
    bool mergeGuest = false,
  }) async {
    if (busy || profile != null || religious.profile != null) return false;
    busy = true;
    error = null;
    final generation = ++_generation;
    _emit();
    try {
      final data = await _request(
        'POST',
        '/account/login',
        data: {
          'email': email.trim(),
          'password': password,
          'device': await deviceInfo(),
        },
      );
      if (_disposed || generation != _generation) return false;
      _handlingReligious = true;
      try {
        if (data['religious_session'] case final Map session) {
          await religious.acceptSession(
            Map<String, dynamic>.from(session),
            guest: religious.entities(),
            mergeGuest: mergeGuest,
          );
        }
        _observedReligiousToken = religious.token;
      } finally {
        _handlingReligious = false;
      }
      if (_disposed || generation != _generation) return false;
      await _accept(data, generation);
      return true;
    } on DioException catch (e) {
      final response = e.response?.data;
      final errors = response is Map ? response['errors'] : null;
      final emailErrors = errors is Map ? errors['email'] : null;
      if (emailErrors is List &&
          emailErrors.contains('ambiguous_credentials')) {
        error = 'account.ambiguousCredentials';
      } else if (emailErrors is List &&
          emailErrors.contains('beneficiary_enrollment_required')) {
        error = 'account.beneficiaryEnrollmentRequired';
      } else if (e.response?.statusCode == 422 &&
          emailErrors is List &&
          emailErrors.contains('invalid_credentials')) {
        error = 'account.invalidCredentials';
      } else if (e.response?.statusCode == 503 &&
          response is Map &&
          response['message'] == 'app_accounts_disabled') {
        error = null;
        await religious.authenticate(
          register: false,
          name: '',
          email: email,
          password: password,
          mergeGuest: mergeGuest,
        );
        return religious.profile != null && !religious.sessionExpired;
      } else {
        error = 'account.failed';
      }
      return false;
    } catch (_) {
      error = 'account.failed';
      return false;
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<void> refresh() async {
    final token = _token, generation = _generation;
    if (token == null) return;
    try {
      final data = await _request('GET', '/account/session', token: token);
      if (_disposed || token != _token || generation != _generation) return;
      profile = data;
      verified = true;
      permissions
        ..clear()
        ..addAll(List<String>.from(data['permissions'] as List? ?? []));
    } catch (e) {
      if (_disposed || token != _token || generation != _generation) return;
      // An already verified association account may keep working from the
      // encrypted offline store. The server rechecks each queued operation.
      // Restored accounts still need an initial successful verification.
      if (verified &&
          (beneficiary || can('association.enter')) &&
          e is DioException &&
          (e.response == null ||
              e.response?.statusCode == 429 ||
              (e.response?.statusCode ?? 0) >= 500)) {
        return;
      }
      verified = false;
      permissions.clear();
      _adminToken = null;
      if (e is DioException && [401, 403].contains(e.response?.statusCode)) {
        _token = null;
        profile = null;
        error = 'account.expired';
        await _store(null);
      }
    }
    _emit();
  }

  Future<bool> link(
    String provider,
    String email,
    String password,
    String currentPassword, {
    String? currentGoogleToken,
    String? currentFacebookToken,
    String? currentFacebookNonce,
  }) async {
    if (busy || !verified || _token == null || areas.length != 1) return false;
    busy = true;
    error = null;
    final generation = ++_generation;
    final token = _token;
    _emit();
    try {
      final data = await _request(
        'POST',
        '/account/link',
        token: token,
        data: {
          'provider': provider,
          'email': email.trim(),
          'password': password,
          'current_password': currentPassword,
          'current_id_token': ?currentGoogleToken,
          'current_facebook_token': ?currentFacebookToken,
          'current_facebook_nonce': ?currentFacebookNonce,
          'device': await deviceInfo(),
        },
      );
      if (_disposed || generation != _generation) return false;
      _handlingReligious = true;
      try {
        if (data['religious_session'] case final Map personal) {
          await religious.acceptSession(
            Map<String, dynamic>.from(personal),
            guest: religious.entities(),
            mergeGuest: false,
          );
        }
        _observedReligiousToken = religious.token;
      } finally {
        _handlingReligious = false;
      }
      _adminToken = null;
      await _accept(data, generation);
      return true;
    } catch (_) {
      error = 'account.failed';
      return false;
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<Map<String, dynamic>> associationRequest(
    String method,
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    final common =
        path == 'devices' ||
        path == 'heartbeat' ||
        path.startsWith('inbox') ||
        path.startsWith('media/') ||
        path.startsWith('conversations/') ||
        path.startsWith('threads/') ||
        path.startsWith('support/') ||
        path.startsWith('transfers/');
    if (!verified ||
        _token == null ||
        !common && !areas.contains('association')) {
      throw StateError('No verified association session');
    }
    final generation = _generation, token = _token;
    try {
      final result = await _request(
        method,
        '/association/$path',
        token: token,
        data: data,
        timeout: timeout,
      );
      if (_disposed || generation != _generation || token != _token)
        throw StateError('Session changed');
      return result;
    } on DioException catch (error) {
      final response = error.response?.data;
      if (generation == _generation &&
          response is Map &&
          response['message'] == 'association_location_required') {
        profile = {
          ...?profile,
          'beneficiary_access': false,
          'beneficiary_location_required': true,
        };
        _emit();
      } else if ([401, 403].contains(error.response?.statusCode) &&
          generation == _generation) {
        _adminToken = null;
        verified = false;
        permissions.clear();
        this.error = 'admin.denied';
        _emit();
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> downloadAssociationMedia(
    String id,
    String destination, {
    bool administration = false,
    ProgressCallback? onProgress,
  }) async {
    if (!RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id))
      throw const FormatException('Invalid attachment');
    return downloadAssociationAttachment(
      'media/$id',
      destination,
      administration: administration,
      onProgress: onProgress,
    );
  }

  Future<Map<String, dynamic>> downloadAssociationAttachment(
    String path,
    String destination, {
    bool administration = false,
    ProgressCallback? onProgress,
  }) async {
    if (!RegExp(
          r'^(media/[0-9a-fA-F-]{36}|legacy-media/[a-z0-9-]+/[1-9][0-9]*/[a-z0-9_]+(?:\?index=[0-9]+)?)$',
        ).hasMatch(path) ||
        !administration && !path.startsWith('media/'))
      throw const FormatException('Invalid attachment route');
    final metadataPath = '$path${path.contains('?') ? '&' : '?'}metadata=1';
    final metadata = administration
        ? await adminRequest('GET', 'association/$metadataPath')
        : await associationRequest('GET', metadataPath);
    final generation = _generation,
        token = administration ? _adminToken : _token;
    await dio.download(
      '${administration ? '/admin' : ''}/association/$path',
      destination,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      onReceiveProgress: onProgress,
    );
    if (_disposed ||
        generation != _generation ||
        token != (administration ? _adminToken : _token))
      throw StateError('Session changed');
    return metadata;
  }

  Future<Map<String, dynamic>> downloadAssociationExport(
    String module,
    String destination, {
    Map<String, String> filter = const {},
    ProgressCallback? onProgress,
  }) async {
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(module)) {
      throw const FormatException('Invalid export module');
    }
    final metadataQuery = Uri(
      queryParameters: {...filter, 'metadata': '1'},
    ).query;
    final metadata = await adminRequest(
      'GET',
      'association/exports/$module?$metadataQuery',
    );
    final generation = _generation, token = _adminToken;
    final query = Uri(queryParameters: filter).query;
    await dio.download(
      '/admin/association/exports/$module${query.isEmpty ? '' : '?$query'}',
      destination,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      onReceiveProgress: onProgress,
    );
    if (_disposed || generation != _generation || token != _adminToken) {
      throw StateError('Session changed');
    }
    return metadata;
  }

  Future<Map<String, dynamic>> adminRequest(
    String method,
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    if (!admin || _token == null) {
      throw StateError('No verified administration session');
    }
    final generation = _generation, token = _token;
    try {
      if (_adminToken == null ||
          _adminExpires == null ||
          DateTime.now()
              .add(const Duration(seconds: 10))
              .isAfter(_adminExpires!)) {
        await (_openingAdmin ??= (() async {
          final session = await _request(
            'POST',
            '/admin/session',
            token: token,
          );
          if (_disposed || generation != _generation || token != _token) {
            throw StateError('Session changed');
          }
          _adminToken = session['token'] as String;
          _adminExpires = DateTime.parse(session['expires_at'] as String);
          final updated = Set<String>.from(session['permissions'] as List);
          if (updated.length != permissions.length ||
              !permissions.containsAll(updated)) {
            permissions
              ..clear()
              ..addAll(updated);
            _emit();
          }
        })().whenComplete(() => _openingAdmin = null));
      }
      final result = await _request(
        method,
        '/admin/$path',
        token: _adminToken,
        data: data,
        timeout: timeout,
      );
      if (_disposed || generation != _generation || token != _token) {
        throw StateError('Session changed');
      }
      return result;
    } on DioException catch (e) {
      final data = e.response?.data;
      final associationDenied =
          e.response?.statusCode == 403 &&
          path.startsWith('association/') &&
          data is Map &&
          const {
            'association_access_denied',
            'association_global_locale_required',
            'association_scope_required',
            'association_permission_denied',
            'application_access_disabled',
            'permission_denied',
          }.contains(data['message']);
      if (!associationDenied &&
          [401, 403].contains(e.response?.statusCode) &&
          generation == _generation) {
        _adminToken = null;
        verified = false;
        permissions.clear();
        error = 'admin.denied';
        _emit();
      }
      rethrow;
    }
  }

  Future<void> logout({bool includeReligious = true}) async {
    if (busy || (includeReligious && religious.busy)) return;
    busy = true;
    final token = _token;
    ++_generation;
    _token = null;
    _adminToken = null;
    _adminExpires = null;
    profile = null;
    permissions.clear();
    verified = false;
    _observedReligiousToken = null;
    _handlingReligious = true;
    _emit();
    try {
      await _store(null);
      if (token != null) {
        try {
          await _request('POST', '/account/logout', token: token);
        } catch (_) {
          /* Local logout works offline. */
        }
      }
      if (includeReligious) await religious.logout();
    } finally {
      busy = false;
      _handlingReligious = false;
      _emit();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    if (_listening) religious.removeListener(_religiousChanged);
    dio.close(force: true);
    super.dispose();
  }
}
