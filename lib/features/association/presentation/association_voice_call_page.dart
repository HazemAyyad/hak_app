import '../../account/data/app_session.dart';
import '../../admin/data/association_repository.dart';
import '../../admin/data/association_store.dart';
import 'association_guard.dart';
import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;
import 'association_permissions.dart';

import '../data/association_conversations_repository.dart';
import 'association_labels.dart';

class AssociationVoiceCallPage extends StatefulWidget {
  const AssociationVoiceCallPage({
    super.key,
    required this.repository,
    required this.callId,
    required this.peerName,
    required this.peerOnline,
    required this.initialState,
  });

  final AssociationConversationsRepository repository;
  final String callId;
  final String peerName;
  final bool peerOnline;
  final Map<dynamic, dynamic> initialState;

  @override
  State<AssociationVoiceCallPage> createState() =>
      _AssociationVoiceCallPageState();
}

class _AssociationVoiceCallPageState extends State<AssociationVoiceCallPage> {
  RtcEngine? _engine;
  Timer? _timer, _clock, _closeTimer;
  DateTime? _answeredAt;
  bool _ringAcknowledged = false, _confirmedRing = false;
  int _duration = 0;
  String _status = '';
  String _participant = '';
  String? _error;
  bool _busy = false, _joining = false, _muted = false, _speaker = false;
  bool _refreshing = false, _connected = false, _lockScreenVisible = false;
  bool _microphoneDenied = false;
  bool _localRinging = false;

  Future<void> _setRinging(bool ringing) async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _localRinging == ringing)
      return;
    _localRinging = ringing;
    try {
      await const MethodChannel(
        'com.haqfoundation.haq_app/association_permissions',
      ).invokeMethod<void>(
        ringing ? 'startIncomingRingtone' : 'stopIncomingRingtone',
        widget.callId,
      );
    } on PlatformException {
      _localRinging = false;
    } on MissingPluginException {
      _localRinging = false;
    }
  }

  String get _path => 'voice-calls/${widget.callId}';
  bool get _terminal =>
      ['ended', 'rejected', 'missed', 'left'].contains(_status) ||
      ['rejected', 'left'].contains(_participant);

  @override
  void initState() {
    super.initState();
    _status = widget.initialState['status'] as String? ?? '';
    _participant = widget.initialState['participant_status'] as String? ?? '';
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _connected && !_terminal) setState(() {});
    });
    unawaited(_refresh());
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_refresh()),
    );
  }

  Future<void> _showOverLockScreen(bool show) async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _lockScreenVisible == show)
      return;
    _lockScreenVisible = show;
    try {
      await const MethodChannel(
        'com.haqfoundation.haq_app/association_permissions',
      ).invokeMethod<void>('showActiveCallOnLockScreen', show);
    } on PlatformException {
      _lockScreenVisible = false;
    } on MissingPluginException {
      _lockScreenVisible = false;
    }
  }

  Future<void> _refresh() async {
    if (_refreshing || !mounted || _terminal) return;
    if (!widget.repository.current) {
      await _showOverLockScreen(false);
      await _release();
      return;
    }
    _refreshing = true;
    try {
      final state = await widget.repository.read(_path, cache: false);
      if (!mounted || !widget.repository.current) return;
      setState(() {
        _status = state['status'] as String;
        _participant = state['participant_status'] as String;
        _confirmedRing = state['ringing_confirmed'] == true;
        _answeredAt = DateTime.tryParse('${state['answered_at'] ?? ''}');
        _duration = (state['duration_seconds'] as num?)?.toInt() ?? 0;
      });
      await _setRinging(
        !_terminal && ['invited', 'ringing'].contains(_participant),
      );
      if (_status == 'active' &&
          _participant == 'accepted' &&
          ModalRoute.of(context)?.isCurrent == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_terminal &&
              ModalRoute.of(context)?.isCurrent == true) {
            unawaited(_showOverLockScreen(true));
          }
        });
      }
      if (_participant == 'invited' && !_ringAcknowledged) {
        await widget.repository.transient(_path, {'action': 'ring'});
        _ringAcknowledged = true;
      }
      if (_terminal) {
        if (_status == 'ended') {
          _closeTimer ??= Timer(const Duration(milliseconds: 1800), () {
            if (mounted) unawaited(_dismiss());
          });
        } else {
          await _showOverLockScreen(false);
        }
        await _release();
      } else if (_status == 'active' &&
          ['caller', 'accepted'].contains(_participant) &&
          _engine == null &&
          !_joining &&
          _error == null) {
        await _join();
      }
    } catch (_) {
      if (!widget.repository.current) await _release();
      if (mounted) setState(() => _error = 'تعذّر تحديث حالة المكالمة.');
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _join() async {
    _joining = true;
    try {
      if (!await requestAssociationMicrophone()) {
        if (mounted) {
          setState(() {
            _microphoneDenied = true;
            _error = 'اسمح باستخدام الميكروفون للانضمام.';
          });
        }
        return;
      }
      if (!mounted || !widget.repository.current) return;
      final media = await widget.repository.transient('$_path/media', {});
      if (!mounted || !widget.repository.current) return;
      final engine = createAgoraRtcEngine();
      _engine = engine;
      await engine.initialize(
        RtcEngineContext(appId: media['app_id'] as String),
      );
      if (!mounted || !identical(_engine, engine)) return;
      engine.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (_, elapsed) {
            if (mounted && identical(_engine, engine))
              setState(() => _connected = true);
            unawaited(
              FlutterCallkitIncoming.setCallConnected(
                widget.callId,
              ).catchError((Object _) {}),
            );
          },
          onTokenPrivilegeWillExpire: (_, __) async {
            try {
              final update = await widget.repository.transient(
                '$_path/media',
                {},
              );
              if (mounted && identical(_engine, engine)) {
                await engine.renewToken(update['token'] as String);
              }
            } catch (_) {
              if (mounted)
                setState(() => _error = 'تعذّر تمديد الاتصال الصوتي.');
            }
          },
        ),
      );
      await engine.enableAudio();
      await engine.joinChannel(
        token: media['token'] as String,
        channelId: media['channel'] as String,
        uid: media['uid'] as int,
        options: const ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileCommunication,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
          autoSubscribeAudio: true,
        ),
      );
      if (mounted) setState(() {});
    } catch (_) {
      await _release();
      if (mounted)
        setState(() => _error = 'تعذّر الانضمام إلى الاتصال الصوتي.');
    } finally {
      _joining = false;
    }
  }

  Future<void> _release() async {
    await _setRinging(false);
    final engine = _engine;
    if (_terminal)
      unawaited(
        FlutterCallkitIncoming.endCall(widget.callId).catchError((Object _) {}),
      );
    _engine = null;
    _connected = false;
    if (engine == null) return;
    try {
      await engine.leaveChannel();
    } finally {
      await engine.release();
    }
  }

  Future<void> _dismiss() async {
    _closeTimer?.cancel();
    await _showOverLockScreen(false);
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Future<void> _respond(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.transient(_path, {'action': action});
      await _setRinging(false);
      if (!mounted) return;
      if (action == 'leave' || action == 'reject') {
        await _showOverLockScreen(false);
        unawaited(
          FlutterCallkitIncoming.endCall(
            widget.callId,
          ).catchError((Object _) {}),
        );
        await _release();
        if (mounted) Navigator.pop(context);
      } else {
        unawaited(_refresh());
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر تنفيذ الإجراء. حاول مجددًا.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock?.cancel();
    _closeTimer?.cancel();
    unawaited(_showOverLockScreen(false));
    unawaited(_release().catchError((Object _) {}));
    super.dispose();
  }

  String get _elapsed {
    final seconds = _terminal
        ? _duration
        : (_answeredAt == null
              ? 0
              : DateTime.now()
                    .difference(_answeredAt!)
                    .inSeconds
                    .clamp(0, 864000));
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final invited = !_terminal && ['invited', 'ringing'].contains(_participant);
    final theme = Theme.of(context);
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xff124934),
      brightness: theme.brightness,
    );
    final label = switch (_status) {
      'active' when invited => 'مكالمة واردة',
      'active' => !_connected ? 'جارٍ الاتصال…' : 'المكالمة جارية',
      'ringing' when invited => 'مكالمة واردة',
      'ringing' => _confirmedRing ? 'جارٍ الرنين…' : 'جارٍ الاتصال…',
      'rejected' => 'رُفضت المكالمة',
      'missed' => 'مكالمة فائتة',
      'ended' => 'انتهت المكالمة',
      _ => 'جارٍ الاتصال…',
    };
    return PopScope(
      canPop: _terminal || _participant.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy)
          unawaited(_respond(invited ? 'reject' : 'leave'));
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [colors.primaryContainer, colors.surface, colors.surface],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 24,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          children: [
                            CircleAvatar(
                              radius: 69,
                              backgroundColor: colors.surface,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Image.asset(
                                  'assets/branding/haq_logo_transparent.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              widget.peerName,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _participant != 'caller'
                                      ? Icons.call_received_rounded
                                      : Icons.call_made_rounded,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 6),
                                AssociationText(label),
                              ],
                            ),
                            if (!_terminal &&
                                !invited &&
                                _status == 'ringing') ...[
                              const SizedBox(height: 8),
                              AssociationText(
                                widget.peerOnline
                                    ? 'متصل مؤخراً'
                                    : 'آخر ظهور غير متاح',
                              ),
                            ],
                            if (_muted && !_terminal)
                              Chip(
                                avatar: Icon(
                                  Icons.mic_off,
                                  color: colors.error,
                                ),
                                label: const AssociationText(
                                  'الميكروفون مكتوم',
                                ),
                              ),
                            if (_connected || (_terminal && _duration > 0)) ...[
                              const SizedBox(height: 16),
                              Text(
                                _elapsed,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(_error!, textAlign: TextAlign.center),
                              if (_microphoneDenied)
                                OutlinedButton.icon(
                                  onPressed: openAppSettings,
                                  icon: const Icon(Icons.settings_outlined),
                                  label: const AssociationText('فتح الإعدادات'),
                                ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _error = null;
                                    _microphoneDenied = false;
                                  });
                                  unawaited(_refresh());
                                },
                                child: const AssociationText('إعادة المحاولة'),
                              ),
                            ],
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 28, bottom: 12),
                          child: Column(
                            children: [
                              if (invited)
                                OverflowBar(
                                  alignment: MainAxisAlignment.center,
                                  spacing: 12,
                                  overflowSpacing: 12,
                                  children: [
                                    FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _respond('accept'),
                                      icon: const Icon(Icons.call_rounded),
                                      label: const AssociationText('الرد'),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(128, 56),
                                        backgroundColor: const Color(
                                          0xff167a41,
                                        ),
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                    FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _respond('reject'),
                                      icon: const Icon(Icons.call_end_rounded),
                                      label: const AssociationText('رفض'),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(128, 56),
                                        backgroundColor: const Color(
                                          0xffb3261e,
                                        ),
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                  ],
                                )
                              else if (!_terminal &&
                                  _participant.isNotEmpty) ...[
                                if (_engine != null)
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      _control(
                                        context,
                                        icon: _muted
                                            ? Icons.mic_off_rounded
                                            : Icons.mic_rounded,
                                        label: _muted
                                            ? 'تشغيل الميكروفون'
                                            : 'كتم الميكروفون',
                                        color: colors.primary,
                                        action: () async {
                                          await _engine?.muteLocalAudioStream(
                                            !_muted,
                                          );
                                          if (mounted)
                                            setState(() => _muted = !_muted);
                                        },
                                      ),
                                      _control(
                                        context,
                                        icon: _speaker
                                            ? Icons.volume_up_rounded
                                            : Icons.hearing_rounded,
                                        label: 'مكبر الصوت',
                                        color: colors.primary,
                                        action: () async {
                                          await _engine?.setEnableSpeakerphone(
                                            !_speaker,
                                          );
                                          if (mounted)
                                            setState(
                                              () => _speaker = !_speaker,
                                            );
                                        },
                                      ),
                                    ],
                                  ),
                                const SizedBox(height: 28),
                                FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _respond('leave'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: colors.error,
                                    foregroundColor: colors.onError,
                                  ),
                                  icon: const Icon(Icons.call_end_rounded),
                                  label: AssociationText(
                                    _connected ? 'إنهاء المكالمة' : 'إلغاء',
                                  ),
                                ),
                              ] else if (_terminal)
                                FilledButton(
                                  onPressed: _dismiss,
                                  child: const AssociationText(
                                    'العودة للمحادثة',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _control(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required Future<void> Function() action,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 68,
          child: IconButton.filled(
            tooltip: associationText(context, label),
            style: IconButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
            ),
            onPressed: _busy ? null : () => unawaited(action()),
            icon: Icon(icon, size: 30),
          ),
        ),
        const SizedBox(height: 8),
        AssociationText(label),
      ],
    );
  }
}

class AssociationIncomingVoicePage extends StatefulWidget {
  const AssociationIncomingVoicePage({
    super.key,
    required this.session,
    required this.callId,
    required this.staff,
    required this.callerName,
  });
  final AppSession session;
  final String callId;
  final bool staff;
  final String callerName;
  @override
  State<AssociationIncomingVoicePage> createState() =>
      _AssociationIncomingVoicePageState();
}

class _AssociationIncomingVoicePageState
    extends State<AssociationIncomingVoicePage> {
  late final owner = '${widget.session.profile?['id']}';
  AssociationStore? _store;
  AssociationRepository? _admin;
  AssociationConversationsRepository? _repository;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store = await AssociationStore.open(owner);
      if (!mounted || '${widget.session.profile?['id']}' != owner) {
        await store.close();
        return;
      }
      _store = store;
      if (widget.staff) _admin = AssociationRepository(widget.session, store);
      setState(
        () => _repository = AssociationConversationsRepository(
          widget.session,
          store,
          administration: _admin,
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _admin?.dispose();
    unawaited(_store?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.session,
    account: owner,
    admin: widget.staff,
    child: _repository == null
        ? Scaffold(
            body: Center(
              child: _failed
                  ? TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('تعذّر فتح المكالمة'),
                    )
                  : const Text('جارٍ فتح المكالمة…'),
            ),
          )
        : AssociationVoiceCallPage(
            repository: _repository!,
            callId: widget.callId,
            peerName: widget.callerName,
            peerOnline: true,
            initialState: const {},
          ),
  );
}
