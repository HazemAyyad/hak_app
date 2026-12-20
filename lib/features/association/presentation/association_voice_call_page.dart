import 'dart:async';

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
  });

  final AssociationConversationsRepository repository;
  final String callId;

  @override
  State<AssociationVoiceCallPage> createState() =>
      _AssociationVoiceCallPageState();
}

class _AssociationVoiceCallPageState extends State<AssociationVoiceCallPage> {
  RtcEngine? _engine;
  Timer? _timer;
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
      });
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
    unawaited(_release().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invited = !_terminal && _participant == 'invited';
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const AssociationText('اتصال صوتي'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.phone_in_talk, size: 52),
              const SizedBox(height: 18),
              AssociationText(switch (_status) {
                'active' when invited => 'اتصال وارد',
                'active' => !_connected ? 'جارٍ الاتصال…' : 'المكالمة جارية',
                'ringing' => invited ? 'اتصال وارد' : 'جارٍ الرنين…',
                'rejected' => 'رُفضت المكالمة',
                'missed' => 'لم يتم الرد',
                'ended' => 'انتهت المكالمة',
                _ => 'جارٍ التحميل…',
              }),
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
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (invited) ...[
                    FilledButton(
                      onPressed: _busy ? null : () => _respond('accept'),
                      child: const AssociationText('قبول'),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _respond('reject'),
                      child: const AssociationText('رفض'),
                    ),
                  ] else if (!_terminal && _participant.isNotEmpty) ...[
                    if (_engine != null) ...[
                      IconButton.filledTonal(
                        tooltip: associationText(
                          context,
                          _muted ? 'تشغيل الميكروفون' : 'كتم الميكروفون',
                        ),
                        icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                        onPressed: () async {
                          final value = !_muted;
                          await _engine?.muteLocalAudioStream(value);
                          if (mounted) setState(() => _muted = value);
                        },
                      ),
                      IconButton.filledTonal(
                        tooltip: associationText(context, 'مكبر الصوت'),
                        icon: Icon(_speaker ? Icons.volume_up : Icons.hearing),
                        onPressed: () async {
                          final value = !_speaker;
                          await _engine?.setEnableSpeakerphone(value);
                          if (mounted) setState(() => _speaker = value);
                        },
                      ),
                    ],
                    FilledButton(
                      onPressed: _busy ? null : () => _respond('leave'),
                      child: const AssociationText('إنهاء المكالمة'),
                    ),
                  ] else if (_terminal)
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const AssociationText('إغلاق'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
