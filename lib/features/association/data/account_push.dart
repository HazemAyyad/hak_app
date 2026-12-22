import 'dart:async';
import 'dart:io';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'native_voice_push.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import 'association_portal_repository.dart';

class AccountPushController extends ChangeNotifier with WidgetsBindingObserver {
  AccountPushController(
    this.session,
    this.preferences, {
    required this.onOpen,
    this.onVoiceCall,
    this.onForeground,
  }) {
    wanted = preferences.getBool('account.push.enabled.v1') ?? true;
    session.addListener(_sessionChanged);
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_heartbeat());
      }
    });
  }
  final AppSession session;
  final SharedPreferences preferences;
  final void Function(int notification, String account) onOpen;
  final void Function(int notification, String account)? onForeground;
  final void Function(
    int thread,
    String call,
    String account,
    bool staff,
    String callerName,
  )?
  onVoiceCall;
  late bool wanted;
  bool active = false,
      nativeVoiceReady = false,
      busy = false,
      available = false,
      _disposed = false,
      _initialized = false,
      _initialChecked = false;
  String? error, _registered;
  Map<String, dynamic>? _pendingOpen;
  Timer? _timer;
  Future<void> _jobs = Future.value();
  StreamSubscription<String>? _tokens;
  StreamSubscription<CallEvent?>? _nativeCalls;
  StreamSubscription<RemoteMessage>? _opened, _foreground;
  final _openedIds = <String>{};
  bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    if (!session.verified || session.profile == null) {
      _registered = null;
      unawaited(preferences.remove(nativeVoiceAccount));
      active = false;
      nativeVoiceReady = false;
      _emit();
      return;
    }
    if (_registered != '${session.profile?['id']}:${session.sessionRevision}') {
      unawaited(reconcile());
    }
    if (_pendingOpen != null) unawaited(openData(_pendingOpen!));
    unawaited(_openNativeVoice());
  }

  Future<void> initialize() => reconcile();
  Future<void> setEnabled(bool value) async {
    await preferences.setBool('account.push.enabled.v1', value);
    wanted = value;
    _emit();
    if (!value && session.verified) {
      try {
        await session.registerDevice(clearPush: true);
      } catch (_) {
        error = 'تعذّر حفظ اختيار إشعارات هذا الحساب. أعد المحاولة.';
      }
      await preferences.remove(nativeVoiceAccount);
      active = false;
      nativeVoiceReady = false;
      _emit();
    } else {
      await reconcile(requestPermission: true, force: true);
    }
  }

  Future<void> reconcile({
    bool requestPermission = false,
    bool force = false,
    String? registration,
  }) {
    final job = _jobs.catchError((Object _) {}).then((_) async {
      if (_disposed || !session.verified || session.profile == null) return;
      final account = '${session.profile?['id']}';
      final revision = '$account:${session.sessionRevision}';
      if (!force && _registered == revision) return;
      busy = true;
      error = null;
      _emit();
      try {
        final capabilities = await session.registerDevice(clearPush: !wanted);
        if (_disposed ||
            '$account:${session.sessionRevision}' != revision ||
            '${session.profile?['id']}' != account) {
          return;
        }
        _registered = revision;
        available = capabilities['push_ready'] == true && supported;
        if (!wanted || !available) {
          active = false;
          nativeVoiceReady = false;
          return;
        }
        if (!_initialized) {
          if (Firebase.apps.isEmpty) await Firebase.initializeApp();
          if (_disposed) return;
          await FirebaseMessaging.instance.setAutoInitEnabled(true);
          if (Platform.isAndroid) {
            await const MethodChannel(
              'com.haqfoundation.haq_app/reminders',
            ).invokeMethod<void>('preparePublicPush');
          }
          _tokens = FirebaseMessaging.instance.onTokenRefresh.listen(
            (token) => unawaited(reconcile(force: true, registration: token)),
          );
          _opened = FirebaseMessaging.onMessageOpenedApp.listen(
            (message) => unawaited(
              openData({...message.data, 'message_id': message.messageId}),
            ),
          );
          _foreground = FirebaseMessaging.onMessage.listen(
            (message) => unawaited(_received(message)),
          );
          if (Platform.isAndroid) {
            await FlutterCallkitIncoming.onBackgroundMessage(
              nativeVoiceBackgroundAction,
            );
          }
          _nativeCalls = FlutterCallkitIncoming.onEvent.listen((event) async {
            if (event == null || _disposed) return;
            if (event is CallEventActionDidUpdateDevicePushTokenVoip) {
              unawaited(reconcile(force: true));
            } else if (event is CallEventActionCallAccept ||
                event is CallEventActionCallDecline) {
              await nativeVoiceBackgroundAction(event);
              await _openNativeVoice();
            } else if (event is CallEventActionCallEnded && session.verified) {
              final extra = event.callKitParams.extra;
              if (extra != null &&
                  '${extra['account_id']}' == '${session.profile?['id']}') {
                try {
                  final path = 'voice-calls/${extra['call_id']}';
                  if (extra['staff'] == '1') {
                    // The call screen also closes the call using its scoped admin session.
                    await answerNativeInvitation(extra, 'reject');
                  } else {
                    await session.associationRequest(
                      'POST',
                      path,
                      data: {'action': 'leave'},
                    );
                  }
                } catch (_) {}
              }
            }
          });
          _initialized = true;
        }
        final permission = requestPermission
            ? await FirebaseMessaging.instance.requestPermission(
                alert: true,
                badge: true,
                sound: true,
              )
            : await FirebaseMessaging.instance.getNotificationSettings();
        if (permission.authorizationStatus != AuthorizationStatus.authorized &&
            permission.authorizationStatus != AuthorizationStatus.provisional) {
          active = false;
          nativeVoiceReady = false;
          return;
        }
        if (Platform.isIOS &&
            await FirebaseMessaging.instance.getAPNSToken() == null) {
          active = false;
          nativeVoiceReady = false;
          error = 'إشعارات الهاتف بانتظار اكتمال التسجيل. أعد المحاولة.';
          return;
        }
        final token =
            registration ?? await FirebaseMessaging.instance.getToken();
        if (_disposed ||
            token == null ||
            !session.verified ||
            '${session.profile?['id']}' != account) {
          return;
        }
        final voipToken = Platform.isIOS
            ? await FlutterCallkitIncoming.getDevicePushTokenVoIP()
            : null;
        if (Platform.isAndroid &&
            requestPermission &&
            !await FlutterCallkitIncoming.canUseFullScreenIntent()) {
          await FlutterCallkitIncoming.requestFullIntentPermission();
        }
        await preferences.setString(nativeVoiceAccount, account);
        await session.registerDevice(
          fcmToken: token,
          nativeVoice: Platform.isAndroid || (voipToken?.isNotEmpty ?? false),
          voipToken: voipToken?.isNotEmpty == true ? voipToken : null,
        );
        active = true;
        nativeVoiceReady =
            Platform.isAndroid || (voipToken?.isNotEmpty ?? false);
        if (!nativeVoiceReady) {
          error = 'إشعارات الهاتف مفعّلة، بانتظار تسجيل المكالمات الواردة.';
        }
        await _openNativeVoice();
        if (!_initialChecked) {
          _initialChecked = true;
          final initial = await FirebaseMessaging.instance.getInitialMessage();
          if (initial != null) {
            await openData({...initial.data, 'message_id': initial.messageId});
          }
        }
      } catch (_) {
        active = false;
        nativeVoiceReady = false;
        error = 'تعذّر تفعيل إشعارات الهاتف. تظل الإشعارات محفوظة في حسابك.';
      } finally {
        busy = false;
        _emit();
      }
    });
    _jobs = job;
    return job;
  }

  Future<void> _openNativeVoice() async {
    if (_disposed || !supported || !session.verified) return;
    try {
      final pending = await pendingNativeVoice('${session.profile?['id']}');
      if (pending != null) await openData(pending);
    } catch (_) {}
  }

  bool _voice(Map<String, dynamic> data) {
    if (data['kind'] != 'haq.voice.v1') return false;
    final owner = '${data['account_id']}';
    final thread = int.tryParse('${data['thread_id']}');
    final call = '${data['call_id']}';
    if (!_disposed &&
        session.verified &&
        owner == '${session.profile?['id']}' &&
        thread != null &&
        thread > 0 &&
        RegExp(r'^[a-f0-9-]{36}$').hasMatch(call) &&
        _openedIds.add('voice:$call')) {
      if (_openedIds.length > 100) _openedIds.remove(_openedIds.first);
      onVoiceCall?.call(
        thread,
        call,
        owner,
        data['staff'] == '1',
        '${data['caller_name'] ?? 'حق'}',
      );
    }
    return true;
  }

  Future<void> _received(RemoteMessage message) async {
    final data = message.data;
    if (_voice(data)) return;
    if (_disposed ||
        data['kind'] != 'haq.association.v1' ||
        '${data['account_id']}' != '${session.profile?['id']}' ||
        !session.verified) {
      return;
    }
    final id = int.tryParse('${data['notification_id']}');
    if (id == null || id < 1) return;
    final account = '${session.profile?['id']}';
    AssociationStore? store;
    try {
      store = await AssociationStore.open(account);
      await AssociationPortalRepository(
        session,
        store,
      ).acknowledge(id, 'delivered');
    } catch (_) {
      /* The inbox remains the source of truth. */
    } finally {
      await store?.close();
    }
    if (!_disposed &&
        session.verified &&
        '${session.profile?['id']}' == account) {
      onForeground?.call(id, account);
    }
  }

  Future<void> openData(Map<String, dynamic> data) async {
    if (data['kind'] == 'haq.voice.v1' && !_disposed) {
      if (!session.verified) {
        _pendingOpen = data;
        return;
      }
      _pendingOpen = null;
      _voice(data);
      return;
    }
    if (_disposed || data['kind'] != 'haq.association.v1') return;
    _pendingOpen = data;
    final account = '${data['account_id']}';
    final id = int.tryParse('${data['notification_id']}');
    if (id == null ||
        id < 1 ||
        !session.verified ||
        '${session.profile?['id']}' != account) {
      return;
    }
    final key = '${data['message_id'] ?? 'notification:$id'}';
    _pendingOpen = null;
    if (!_openedIds.add(key)) return;
    if (_openedIds.length > 100) _openedIds.remove(_openedIds.first);
    onOpen(id, account);
  }

  Future<void> _heartbeat() async {
    if (_disposed || !session.verified || session.profile == null) return;
    if (wanted && !busy && (!active || !nativeVoiceReady)) {
      unawaited(reconcile(force: true));
    }
    AssociationStore? store;
    try {
      await session.heartbeat();
      if (_disposed || !session.verified) return;
      store = await AssociationStore.open('${session.profile?['id']}');
      await AssociationPortalRepository(session, store).syncReceipts();
    } catch (_) {
      /* Retry on the next active heartbeat. */
    } finally {
      await store?.close();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(reconcile(force: true));
      unawaited(_heartbeat());
      unawaited(_openNativeVoice());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    session.removeListener(_sessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_tokens?.cancel());
    unawaited(_opened?.cancel());
    unawaited(_foreground?.cancel());
    unawaited(_nativeCalls?.cancel());
    super.dispose();
  }
}
