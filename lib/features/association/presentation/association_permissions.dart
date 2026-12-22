import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../account/data/app_session.dart';
import '../data/account_push.dart';
import 'association_questions.dart';

const _permissionChannel = MethodChannel(
  'com.haqfoundation.haq_app/association_permissions',
);

Future<bool> verifyAssociationLocationIfGranted(AppSession session) async {
  if (session.profile?['beneficiary_location_required'] != true) return true;
  final revision = session.sessionRevision;
  try {
    final status = await const MethodChannel(
      'com.haqfoundation.haq_app/prayer',
    ).invokeMapMethod<String, dynamic>('status');
    if (status?['permission'] != true || status?['enabled'] != true) {
      return false;
    }
    if (!session.verified || session.sessionRevision != revision) return false;
    final location = await associationDeviceLocation();
    if (!session.verified || session.sessionRevision != revision) return false;
    return await session.verifyAssociationLocation(location);
  } catch (_) {
    return false;
  }
}

Future<bool> requestAssociationMicrophone() async {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return await _permissionChannel.invokeMethod<bool>('microphone') ?? false;
  }
  return (await Permission.microphone.request()).isGranted;
}

Future<bool> _microphoneGranted() async {
  try {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _permissionChannel.invokeMethod<bool>('microphoneStatus') ??
          false;
    }
    return await Permission.microphone.isGranted;
  } catch (_) {
    return false;
  }
}

Future<void> showAssociationPermissions(
  BuildContext context,
  AppSession session,
  AccountPushController? push, {
  bool firstVisit = false,
}) async {
  if (kIsWeb ||
      ![
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform)) {
    return;
  }
  final prefs = await SharedPreferences.getInstance();
  final account = '${session.profile?['id']}';
  final key = 'haq.association.permissions.v2.$account';
  final locationRequired =
      session.profile?['beneficiary_location_required'] == true;
  final microphoneGranted = await _microphoneGranted();
  if (!context.mounted ||
      (firstVisit &&
          (prefs.getBool(key) ?? false) &&
          !locationRequired &&
          microphoneGranted &&
          (push == null || push.active && push.nativeVoiceReady))) {
    return;
  }
  await prefs.setBool(key, true);
  if (!context.mounted ||
      !session.verified ||
      '${session.profile?['id']}' != account) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _AssociationPermissionsSheet(
      session: session,
      push: push,
      microphoneGranted: microphoneGranted,
    ),
  );
}

class _AssociationPermissionsSheet extends StatefulWidget {
  const _AssociationPermissionsSheet({
    required this.session,
    required this.push,
    required this.microphoneGranted,
  });
  final AppSession session;
  final AccountPushController? push;
  final bool microphoneGranted;
  @override
  State<_AssociationPermissionsSheet> createState() =>
      _AssociationPermissionsSheetState();
}

class _AssociationPermissionsSheetState
    extends State<_AssociationPermissionsSheet> {
  bool _working = false;
  late bool _micGranted = widget.microphoneGranted;
  String? _result;

  Future<bool> _enableMicrophone() async {
    final granted = await requestAssociationMicrophone();
    if (mounted) setState(() => _micGranted = granted);
    return granted;
  }

  Future<String> _enableNotifications() async {
    final push = widget.push;
    if (push == null) return 'الإشعارات قيد الإعداد. حاول مجددًا.';
    if (!push.wanted) {
      await push.setEnabled(true);
    } else {
      await push.reconcile(requestPermission: true, force: true);
    }
    if (!push.active) {
      return push.error ?? 'راجع إذن الإشعارات في إعدادات الهاتف.';
    }
    return push.nativeVoiceReady
        ? 'الإشعارات والمكالمات الواردة مفعّلة.'
        : 'الإشعارات مفعّلة، بانتظار تسجيل المكالمات الواردة.';
  }

  Future<String> _verifyLocation() async {
    final revision = widget.session.sessionRevision;
    final location = await associationDeviceLocation(context);
    if (!mounted ||
        !widget.session.verified ||
        widget.session.sessionRevision != revision) {
      return 'تغيّر الحساب، أعد فتح الصلاحيات.';
    }
    return await widget.session.verifyAssociationLocation(location)
        ? 'تم التحقق من الموقع.'
        : 'تعذّر التحقق من أهلية الموقع.';
  }

  Future<String> _enableAll() async {
    final account = widget.session.profile?['id'];
    final notification = await _enableNotifications();
    if (!mounted || widget.session.profile?['id'] != account) {
      return notification;
    }
    final microphone = await _enableMicrophone();
    if (!mounted || widget.session.profile?['id'] != account) {
      return notification;
    }
    final location =
        widget.session.profile?['beneficiary_location_required'] == true
        ? await _verifyLocation()
        : 'الموقع جاهز لخدمات الجمعية.';
    return '$notification\n${microphone ? 'تم السماح بالميكروفون.' : 'الميكروفون يحتاج إذنًا من الإعدادات.'}\n$location';
  }

  Future<void> _request(Future<String> Function() action) async {
    if (_working) return;
    setState(() {
      _working = true;
      _result = null;
    });
    try {
      final result = await action();
      if (mounted) setState(() => _result = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => _result =
              'تعذّر إكمال الإعداد. راجع صلاحيات حق في إعدادات الهاتف.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'صلاحيات خدمات الجمعية',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            _item(
              Icons.notifications_active_outlined,
              'الإشعارات',
              widget.push?.nativeVoiceReady == true
                  ? 'مفعّلة للمكالمات والرسائل.'
                  : 'مطلوبة لاستقبال المكالمات والرسائل وتحديثات الطلبات.',
              _enableNotifications,
            ),
            _item(
              Icons.mic_none,
              'الميكروفون',
              _micGranted ? 'مفعّل.' : 'مطلوب للتحدث في المكالمات الصوتية.',
              () async => await _enableMicrophone()
                  ? 'تم السماح بالميكروفون.'
                  : 'يمكن السماح بالميكروفون من إعدادات الهاتف.',
            ),
            if (widget.session.profile?['beneficiary_location_required'] ==
                true)
              _item(
                Icons.location_on_outlined,
                'الموقع أثناء الاستخدام',
                'للتحقق من الدولة المتاحة لخدمات الجمعية عند الحاجة.',
                _verifyLocation,
              ),
            if (defaultTargetPlatform == TargetPlatform.android)
              _item(
                Icons.screen_lock_portrait,
                'المكالمات على شاشة القفل',
                'اسمح بعرض المكالمات بملء الشاشة وبفتحها في الخلفية على الأجهزة التي تتطلب ذلك.',
                () async {
                  if (!await FlutterCallkitIncoming.canUseFullScreenIntent()) {
                    await FlutterCallkitIncoming.requestFullIntentPermission();
                  } else {
                    await _permissionChannel.invokeMethod<void>('callSettings');
                  }
                  return 'فعّل ظهور المكالمات على شاشة القفل في إعدادات حق.';
                },
              ),
            if (_result != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(_result!, textAlign: TextAlign.center),
              ),
            FilledButton(
              onPressed: _working ? null : () => _request(_enableAll),
              child: const Text('تفعيل الصلاحيات'),
            ),
            TextButton(
              onPressed: _working ? null : () => openAppSettings(),
              child: const Text('فتح إعدادات الهاتف'),
            ),
            TextButton(
              onPressed: _working ? null : () => Navigator.pop(context),
              child: const Text('لاحقًا'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _item(
    IconData icon,
    String title,
    String detail,
    Future<String> Function() action,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(detail),
    trailing: const Icon(Icons.chevron_right),
    onTap: _working ? null : () => _request(action),
  );
}
