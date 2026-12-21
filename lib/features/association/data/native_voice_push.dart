import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../quran/data/haq_api.dart';

const _pendingAccept = 'haq.voice.native.accept';
const nativeVoiceAccount = 'haq.voice.native.account';

Future<bool> answerNativeInvitation(
  Map<String, dynamic> data,
  String action,
) async {
  final id = '${data['call_id']}';
  if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(id) || data['invitation'] is! String)
    return false;
  try {
    final response =
        await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 5),
          ),
        ).post(
          '$haqApiBase/v2/association/voice-invitations/$id',
          data: {'action': action, 'invitation': data['invitation']},
        );
    return response.statusCode == 200 &&
        (response.data['data']['status'] == 'active' ||
            response.data['data']['status'] == 'ringing');
  } catch (_) {
    return false;
  }
}

@pragma('vm:entry-point')
Future<void> nativeVoiceFirebaseBackground(RemoteMessage message) async {
  if (message.data['kind'] != 'haq.voice.v1' ||
      message.notification != null ||
      !Platform.isAndroid)
    return;
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  final preferences = await SharedPreferences.getInstance();
  await preferences.reload();
  final data = message.data;
  if ('${data['account_id']}' != preferences.getString(nativeVoiceAccount))
    return;
  final expiration = int.tryParse('${data['expires_at']}');
  final remaining = expiration == null
      ? 60000
      : expiration * 1000 - DateTime.now().millisecondsSinceEpoch;
  if (remaining <= 0) return;
  await FlutterCallkitIncoming.showCallkitIncoming(
    CallKitParams(
      id: '${data['call_id']}',
      nameCaller: '${data['caller_name'] ?? 'حق'}',
      appName: 'حق',
      handle: '↙ اتصال صوتي وارد',
      type: 0,
      duration: remaining.clamp(1, 60000).toInt(),
      extra: data,
      missedCallNotification: const NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: 'مكالمة لم يتم الرد عليها',
      ),
      android: const AndroidParams(
        isCustomNotification: false,
        isShowFullLockedScreen: true,
        isShowLogo: true,
        isShowCallID: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#124934',
        actionColor: '#21884e',
        textColor: '#FFFFFF',
        textAccept: 'رد',
        textDecline: 'رفض',
        incomingCallNotificationChannelName: 'مكالمات حق',
        missedCallNotificationChannelName: 'المكالمات الفائتة',
      ),
    ),
  );
  await answerNativeInvitation(data, 'ring');
}

@pragma('vm:entry-point')
Future<void> nativeVoiceBackgroundAction(CallEvent event) async {
  final params = switch (event) {
    CallEventActionCallAccept(:final callKitParams) => callKitParams,
    CallEventActionCallDecline(:final callKitParams) => callKitParams,
    CallEventActionCallEnded(:final callKitParams) => callKitParams,
    _ => null,
  };
  final data = params?.extra;
  if (data == null) return;
  final action = event is CallEventActionCallAccept
      ? 'accept'
      : event is CallEventActionCallEnded
      ? 'leave'
      : 'reject';
  if (action == 'accept' && await answerNativeInvitation(data, action)) {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_pendingAccept, jsonEncode(data));
  } else if (action != 'accept') {
    await answerNativeInvitation(data, action);
  }
}

Future<Map<String, dynamic>?> pendingNativeVoice(String account) async {
  if (Platform.isAndroid) {
    const channel = MethodChannel(
      'com.haqfoundation.haq_app/association_permissions',
    );
    final launch = await channel.invokeMapMethod<String, dynamic>(
      'acceptedCallData',
    );
    if (launch != null && '${launch['account_id']}' == account) {
      if (await answerNativeInvitation(launch, 'accept')) {
        await channel.invokeMethod<void>(
          'clearAcceptedCallData',
          launch['call_id'],
        );
        return launch;
      }
    }
  }
  final preferences = await SharedPreferences.getInstance();
  await preferences.reload();
  final raw = preferences.getString(_pendingAccept);
  if (raw != null) {
    await preferences.remove(_pendingAccept);
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }
  for (final call in await FlutterCallkitIncoming.activeCalls()) {
    if (call.isAccepted && call.extra != null) return call.extra;
  }
  return null;
}
