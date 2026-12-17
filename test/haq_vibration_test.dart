import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/core/device/haq_vibration.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(HaqVibration.channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'Android vibration works without asking for system touch feedback',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final direct = <MethodCall>[];
      final touch = <MethodCall>[];
      messenger.setMockMethodCallHandler(HaqVibration.channel, (call) async {
        direct.add(call);
        return null;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        touch.add(call);
        throw PlatformException(code: 'touch_feedback_disabled');
      });
      await HaqVibration.light();
      await HaqVibration.medium();
      await HaqVibration.completion();
      expect(direct.map((call) => call.method), ['pulse', 'pulse', 'pulse']);
      expect(direct.map((call) => call.arguments), [
        {'strong': false},
        {'strong': true},
        {'strong': true, 'completion': true},
      ]);
      expect(touch, isEmpty);
    },
  );

  test(
    'missing implementation and platform refusal never break counting',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await HaqVibration.light(); // MissingPluginException.
      messenger.setMockMethodCallHandler(HaqVibration.channel, (_) async {
        throw PlatformException(code: 'vibration_unavailable');
      });
      await HaqVibration.medium();
      await HaqVibration.breathing(
        HaqVibrationPhase.inhale,
        const Duration(seconds: 4),
      );
      await HaqVibration.cancel();
    },
  );

  test('iOS keeps native haptics without the Android channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final touch = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      touch.add(call.arguments);
      return null;
    });
    messenger.setMockMethodCallHandler(HaqVibration.channel, (_) async {
      fail('iOS must not call the Android vibration channel');
    });
    await HaqVibration.light();
    await HaqVibration.medium();
    await HaqVibration.completion();
    expect(touch, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.heavyImpact',
    ]);
  });
}
