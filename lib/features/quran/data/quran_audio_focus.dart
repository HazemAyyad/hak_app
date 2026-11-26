import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Keeps notification ducking separate from the user's volume and sleep fade.
class QuranAudioFocus {
  QuranAudioFocus({required this.player, required this.resume});

  final AudioPlayer player;
  final Future<void> Function() resume;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
  Future<void>? _connection;
  bool _resumeAfterInterruption = false;
  bool _ducked = false;
  double _volume = 1;

  Future<void> connect(AudioSession session) async {
    try {
      await (_connection ??= _connect(session));
    } catch (_) {
      _connection = null;
      rethrow;
    }
  }

  Future<void> _connect(AudioSession session) async {
    // Keep speech attributes: Android sends us duck events rather than applying
    // automatic ducking, including on Android versions older than API 26.
    await session.configure(
      const AudioSessionConfiguration.speech().copyWith(
        androidWillPauseWhenDucked: false,
      ),
    );
    await listen(
      interruptions: session.interruptionEventStream,
      becomingNoisy: session.becomingNoisyEventStream,
    );
  }

  Future<void> listen({
    required Stream<AudioInterruptionEvent> interruptions,
    required Stream<void> becomingNoisy,
  }) async {
    await close();
    _interruptions = interruptions.listen(_interrupt);
    _noisy = becomingNoisy.listen((_) {
      cancelResume();
      _run(player.pause());
    });
  }

  void cancelResume() => _resumeAfterInterruption = false;

  Future<void> setVolume(double volume) {
    _volume = volume.clamp(0, 1);
    return _applyVolume();
  }

  Future<void> _applyVolume() async {
    await player.setVolume(_volume * (_ducked ? .25 : 1));
    if (kProfileMode) {
      debugPrint(
        'HAQ_AUDIO_VOLUME ducked=$_ducked volume=${player.volume} playing=${player.playing} positionMs=${player.position.inMilliseconds}',
      );
    }
  }

  void _interrupt(AudioInterruptionEvent event) {
    if (kProfileMode) {
      debugPrint(
        'HAQ_AUDIO_FOCUS begin=${event.begin} type=${event.type.name} playing=${player.playing} positionMs=${player.position.inMilliseconds}',
      );
    }
    if (event.begin) {
      if (event.type == AudioInterruptionType.duck) {
        _ducked = true;
        _run(_applyVolume());
      } else {
        // Permanent loss must never restart playback when another app finishes.
        _resumeAfterInterruption =
            event.type == AudioInterruptionType.pause &&
            (_resumeAfterInterruption || player.playing);
        _run(player.pause());
      }
      return;
    }

    if (_ducked) {
      _ducked = false;
      _run(_applyVolume());
    }
    if (event.type == AudioInterruptionType.pause && _resumeAfterInterruption) {
      _resumeAfterInterruption = false;
      // AudioPlayer.play completes at the end of playback, not when it starts.
      _run(resume());
    } else if (event.type == AudioInterruptionType.unknown) {
      cancelResume();
    }
  }

  void _run(Future<void> operation) {
    unawaited(
      operation.catchError((Object error, StackTrace stack) {
        debugPrint('Quran audio interruption: $error');
      }),
    );
  }

  Future<void> close() async {
    cancelResume();
    await _interruptions?.cancel();
    await _noisy?.cancel();
    _interruptions = null;
    _noisy = null;
  }
}
