import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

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
  Timer? _timer, _clock;
  DateTime? _answeredAt;
  bool _ringAcknowledged = false, _confirmedRing = false;
  int _duration = 0;
  String _status = '';
  String _participant = '';
  String? _error;
  bool _busy = false, _joining = false, _muted = false, _speaker = false;
  bool _refreshing = false, _connected = false;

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

  Future<void> _refresh() async {
    if (_refreshing || !mounted || _terminal) return;
    if (!widget.repository.current) {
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
      if (_participant == 'invited' && !_ringAcknowledged) {
        await widget.repository.transient(_path, {'action': 'ring'});
        _ringAcknowledged = true;
      }
      if (_terminal || _participant == 'left' || _participant == 'rejected') {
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
      if (!(await Permission.microphone.request()).isGranted) {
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
    _engine = null;
    _connected = false;
    if (engine == null) return;
    try {
      await engine.leaveChannel();
    } finally {
      await engine.release();
    }
  }

  Future<void> _respond(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.transient(_path, {'action': action});
      if (!mounted) return;
      if (action == 'leave' || action == 'reject') {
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
                            Image.asset(
                              'assets/branding/haq_logo_transparent.png',
                              height: 54,
                              width: 100,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 32),
                            CircleAvatar(
                              radius: 54,
                              backgroundColor: colors.primary,
                              foregroundColor: colors.onPrimary,
                              child: const Icon(Icons.person_rounded, size: 56),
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
                                  invited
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
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    _control(
                                      context,
                                      icon: Icons.call_end_rounded,
                                      label: 'رفض',
                                      color: colors.error,
                                      action: () => _respond('reject'),
                                    ),
                                    _control(
                                      context,
                                      icon: Icons.call_rounded,
                                      label: 'قبول',
                                      color: const Color(0xff21884e),
                                      action: () => _respond('accept'),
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
                                _control(
                                  context,
                                  icon: Icons.call_end_rounded,
                                  label: 'إنهاء المكالمة',
                                  color: colors.error,
                                  action: () => _respond('leave'),
                                ),
                              ] else if (_terminal)
                                FilledButton(
                                  onPressed: () => Navigator.pop(context),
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
