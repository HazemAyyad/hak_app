import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum HaqVibrationPhase { inhale, exhale, hold }

/// Android uses the vibrator directly, independent of system touch feedback.
/// Feature preferences stay with the caller. iOS keeps its native haptics.
abstract final class HaqVibration {
  static const channel = MethodChannel('com.haqfoundation.haq_app/vibration');

  static Future<void> light() => _pulse(false);
  static Future<void> medium() => _pulse(true);

  static Future<void> completion() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _android('pulse', {'strong': true, 'completion': true});
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await HapticFeedback.heavyImpact();
      } on PlatformException {
        // Unavailable hardware must not interrupt counting.
      } on MissingPluginException {
        // The feature can also run without a platform implementation.
      }
    }
  }

  static Future<void> _pulse(bool strong) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _android('pulse', {'strong': strong});
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await (strong
            ? HapticFeedback.mediumImpact()
            : HapticFeedback.selectionClick());
      } on PlatformException {
        // Unavailable hardware must not interrupt counting.
      } on MissingPluginException {
        // The feature can also run without a platform implementation.
      }
    }
  }

  static Future<void> breathing(
    HaqVibrationPhase phase,
    Duration remaining,
  ) async {
    if (remaining <= Duration.zero || kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _android('breathing', {
        'phase': phase.name,
        'milliseconds': remaining.inMilliseconds.clamp(1, 20000),
      });
    } else {
      await light();
    }
  }

  static Future<void> cancel() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _android('cancel');
    }
  }

  static Future<void> _android(String method, [Object? arguments]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // A device policy or unavailable motor must not interrupt the feature.
    } on MissingPluginException {
      // Desktop previews and tests may not have the Android channel.
    }
  }
}
