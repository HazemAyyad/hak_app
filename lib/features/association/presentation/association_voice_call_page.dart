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
        if (mounted)
          setState(() => _error = 'اسمح باستخدام الميكروفون للانضمام.');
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
    final colors = theme.colorScheme;
    final label = switch (_status) {
      'active' when invited => 'اتصال وارد',
      'active' => !_connected ? 'جارٍ الاتصال…' : 'المكالمة جارية',
      'ringing' when invited => 'اتصال وارد',
      'ringing' => _confirmedRing ? 'جارٍ الرنين…' : 'جارٍ الاتصال…',
      'rejected' => 'رُفضت المكالمة',
      'missed' => 'لم يتم الرد',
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
                              TextButton(
                                onPressed: () {
                                  setState(() => _error = null);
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
                                _CallSwipeControl(
                                  enabled: !_busy,
                                  onAccept: () => _respond('accept'),
                                  onEnd: () => _respond('reject'),
                                  endLabel: 'اسحب للرفض',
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
                                _CallSwipeControl(
                                  enabled: !_busy,
                                  onEnd: () => _respond('leave'),
                                  endLabel: 'اسحب لإنهاء المكالمة',
                                ),
                              ] else if (_terminal)
                                FilledButton(
                                  onPressed: _dismiss,
                                  child: const AssociationText('إغلاق'),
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

class _CallSwipeControl extends StatefulWidget {
  const _CallSwipeControl({
    required this.enabled,
    this.onAccept,
    required this.onEnd,
    required this.endLabel,
  });
  final bool enabled;
  final Future<void> Function()? onAccept;
  final Future<void> Function() onEnd;
  final String endLabel;

  @override
  State<_CallSwipeControl> createState() => _CallSwipeControlState();
}

class _CallSwipeControlState extends State<_CallSwipeControl>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  double _offset = 0;
  bool _dragging = false;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _finish(double distance) {
    final progress = _offset / distance;
    setState(() {
      _offset = 0;
      _dragging = false;
    });
    if (!widget.enabled) return;
    if (progress >= .72) unawaited(widget.onEnd());
    if (progress <= -.72 && widget.onAccept != null)
      unawaited(widget.onAccept!());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const green = Color(0xff21884e);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.clamp(180.0, 420.0).toDouble();
          final distance = (width / 2 - 41).clamp(48.0, 180.0);
          return Center(
            child: SizedBox(
              width: width,
              child: Column(
                children: [
                  Container(
                    height: 86,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(48),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (widget.onAccept != null)
                          Positioned(
                            left: 12,
                            child: _target(
                              Icons.call_rounded,
                              green,
                              'رد',
                              widget.onAccept!,
                            ),
                          ),
                        Positioned(
                          right: 12,
                          child: _target(
                            Icons.call_end_rounded,
                            colors.error,
                            'إنهاء أو رفض المكالمة',
                            widget.onEnd,
                          ),
                        ),
                        if (widget.onAccept != null)
                          Positioned(
                            left: 60,
                            child: _arrow(
                              Icons.keyboard_double_arrow_left_rounded,
                              green,
                              -1,
                            ),
                          ),
                        Positioned(
                          right: 60,
                          child: _arrow(
                            Icons.keyboard_double_arrow_right_rounded,
                            colors.error,
                            1,
                          ),
                        ),
                        AnimatedPositioned(
                          duration: _dragging
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          left: width / 2 - 33 + _offset,
                          top: 10,
                          child: GestureDetector(
                            onHorizontalDragStart: widget.enabled
                                ? (_) => setState(() => _dragging = true)
                                : null,
                            onHorizontalDragUpdate: widget.enabled
                                ? (details) => setState(() {
                                    _offset =
                                        (_offset + (details.primaryDelta ?? 0))
                                            .clamp(
                                              widget.onAccept == null
                                                  ? 0.0
                                                  : -distance,
                                              distance,
                                            )
                                            .toDouble();
                                  })
                                : null,
                            onHorizontalDragEnd: (_) => _finish(distance),
                            onHorizontalDragCancel: () => setState(() {
                              _offset = 0;
                              _dragging = false;
                            }),
                            child: Container(
                              width: 66,
                              height: 66,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _offset > 12
                                    ? colors.error
                                    : _offset < -12
                                    ? green
                                    : colors.primary,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Icon(
                                _offset > 12
                                    ? Icons.call_end_rounded
                                    : Icons.phone_rounded,
                                color: colors.onPrimary,
                                size: 31,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 11),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (widget.onAccept != null)
                        const Expanded(
                          child: AssociationText(
                            'اسحب للرد',
                            textAlign: TextAlign.left,
                          ),
                        )
                      else
                        const Spacer(),
                      Expanded(
                        child: AssociationText(
                          widget.endLabel,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _arrow(IconData icon, Color color, double direction) =>
      AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => Transform.translate(
          offset: Offset(direction * _pulse.value * 8, 0),
          child: Opacity(
            opacity: .35 + _pulse.value * .65,
            child: Icon(icon, color: color, size: 28),
          ),
        ),
      );

  Widget _target(
    IconData icon,
    Color color,
    String label,
    Future<void> Function() action,
  ) => Semantics(
    button: true,
    label: label,
    onTap: widget.enabled ? () => unawaited(action()) : null,
    child: CircleAvatar(
      radius: 22,
      backgroundColor: color,
      child: Icon(icon, color: Colors.white, size: 24),
    ),
  );
}

/// Open a call directly when delivered by the native phone interface.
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
