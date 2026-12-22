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

Future<bool> requestAssociationMicrophone() async {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return await _permissionChannel.invokeMethod<bool>('microphone') ?? false;
  }
  return (await Permission.microphone.request()).isGranted;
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
      ].contains(defaultTargetPlatform))
    return;
  final prefs = await SharedPreferences.getInstance();
  final account = '${session.profile?['id']}';
  final key = 'haq.association.permissions.shown.$account';
  if (!context.mounted || (firstVisit && (prefs.getBool(key) ?? false))) return;
  await prefs.setBool(key, true);
  if (!context.mounted ||
      !session.verified ||
      '${session.profile?['id']}' != account)
    return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _AssociationPermissionsSheet(session: session, push: push),
  );
}

class _AssociationPermissionsSheet extends StatefulWidget {
  const _AssociationPermissionsSheet({
    required this.session,
    required this.push,
  });
  final AppSession session;
  final AccountPushController? push;
  @override
  State<_AssociationPermissionsSheet> createState() =>
      _AssociationPermissionsSheetState();
}

class _AssociationPermissionsSheetState
    extends State<_AssociationPermissionsSheet> {
  bool _working = false;
  String? _result;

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
      if (mounted)
        setState(
          () => _result =
              'تعذّر إكمال الإعداد. راجع صلاحيات حق في إعدادات الهاتف.',
        );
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
              'للمكالمات والرسائل وتحديثات الطلبات.',
              () async {
                final push = widget.push;
                if (push == null) return 'الإشعارات قيد الإعداد. حاول مجددًا.';
                if (!push.wanted) {
                  await push.setEnabled(true);
                } else {
                  await push.reconcile(requestPermission: true, force: true);
                }
                return push.active
                    ? 'إشعارات الحساب مفعّلة.'
                    : 'راجع إذن الإشعارات في إعدادات الهاتف.';
              },
            ),
            _item(
              Icons.mic_none,
              'الميكروفون',
              'للتحدث في المكالمات الصوتية.',
              () async => await requestAssociationMicrophone()
                  ? 'تم السماح بالميكروفون.'
                  : 'يمكن السماح بالميكروفون من إعدادات الهاتف.',
            ),
            _item(
              Icons.location_on_outlined,
              'الموقع أثناء الاستخدام',
              'للتحقق من الدولة المتاحة لخدمات الجمعية عند الحاجة.',
              () async {
                final location = await associationDeviceLocation(context);
                final allowed = await widget.session.verifyAssociationLocation(
                  location,
                );
                return allowed
                    ? 'تم التحقق من الموقع.'
                    : 'تعذّر التحقق من أهلية الموقع.';
              },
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
            TextButton(
              onPressed: _working ? null : () => Navigator.pop(context),
              child: const Text('متابعة'),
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
