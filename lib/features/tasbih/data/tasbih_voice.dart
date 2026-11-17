import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract interface class TasbihSpeech {
  Future<String?> start(
    Object owner, {
    required void Function(String, bool) onResult,
    required void Function(bool, String?) onStatus,
    void Function(String)? onSegment,
    VoidCallback? onSpeech,
  });
  Future<void> cancel(Object owner);
}

const continuousSpeechUnavailable =
    'الاستماع المتواصل غير متاح بخدمة الصوت الحالية؛ العدّ اليدوي متاح';
const speechNetworkUnavailable =
    'تعذّر الاتصال بخدمة التعرف على الصوت؛ تحقّق من الإنترنت ثم شغّل الميكروفون مجددًا';

/// One plugin instance and serialized ownership across all counter screens.
/// Initialization is deferred until an explicit microphone press.
class DeviceTasbihSpeech implements TasbihSpeech {
  static final shared = DeviceTasbihSpeech();
  final _speech = SpeechToText();
  Object? _owner;
  void Function(bool, String?)? _status;
  Future<void> _lane = Future.value();
  int _generation = 0;
  String? _arabicLocale;
  AudioSession? _focusSession;
  static const _continuous = MethodChannel(
    'com.haqfoundation.haq_app/continuous_speech',
  );
  static const _continuousEvents = EventChannel(
    'com.haqfoundation.haq_app/continuous_speech_events',
  );
  StreamSubscription<dynamic>? _continuousSubscription;
  bool _nativeRunning = false;
  Completer<bool>? _nativeReady;

  Future<void> idleReminder() async {
    if (_nativeRunning) {
      try {
        await _continuous.invokeMethod<void>('remind');
        return;
      } on PlatformException {
        // Use the system alert where the native tone is unavailable.
      }
    }
    await SystemSound.play(SystemSoundType.alert);
  }

  @override
  Future<String?> start(
    Object owner, {
    required void Function(String, bool) onResult,
    required void Function(bool, String?) onStatus,
    void Function(String)? onSegment,
    VoidCallback? onSpeech,
  }) async {
    final generation = ++_generation;
    _owner = owner;
    _status = onStatus;
    String? error;
    final job = _lane.then((_) async {
      bool current() => _owner == owner && _generation == generation;
      if (!current()) return;
      await _speech.cancel();
      if (!current()) return;
      final ready = await _speech.initialize(
        options: [SpeechToText.androidNoBluetooth],
        onStatus: (status) => _status?.call(status == 'listening', null),
        onError: (failure) => _status?.call(
          false,
          failure.errorMsg.contains('network')
              ? speechNetworkUnavailable
              : 'تعذّر التعرف على الصوت؛ جرّب مجددًا أو عدّ يدويًا',
        ),
      );
      if (!current()) return;
      if (!ready) {
        error = 'الميكروفون غير متاح أو الإذن مرفوض؛ العدّ اليدوي متاح';
        return;
      }
      // Android 13's plugin inventory lists on-device languages only. Absence
      // there must not disable network recognition in an explicitly chosen Arabic session.
      if (_arabicLocale == null) {
        final locales = await _speech.locales().timeout(
          const Duration(seconds: 3),
          onTimeout: () => [],
        );
        _arabicLocale =
            locales
                .where(
                  (locale) => locale.localeId.toLowerCase().startsWith('ar'),
                )
                .firstOrNull
                ?.localeId ??
            'ar-SA';
      }
      if (!current()) return;
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          _focusSession == null) {
        final session = await AudioSession.instance;
        if (!current()) return;
        final granted = await session.setActive(
          true,
          androidAudioFocusGainType:
              AndroidAudioFocusGainType.gainTransientExclusive,
          androidAudioAttributes: const AndroidAudioAttributes(
            usage: AndroidAudioUsage.voiceCommunication,
            contentType: AndroidAudioContentType.speech,
          ),
          androidWillPauseWhenDucked: true,
        );
        if (!current()) {
          if (granted) await session.setActive(false);
          return;
        }
        if (!granted) {
          error = 'تعذّر بدء الاستماع؛ هناك تطبيق آخر يستخدم الصوت';
          return;
        }
        _focusSession = session;
      }
      var nativeAvailable = false;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          nativeAvailable =
              await _continuous.invokeMethod<bool>('available') ?? false;
        } on MissingPluginException {
          /* Earlier Android builds use the ordinary recognizer. */
        }
      }
      if (!current()) return;
      if (nativeAvailable) {
        _nativeRunning = true;
        await _continuousSubscription?.cancel();
        final connected = Completer<void>();
        final listening = Completer<bool>();
        _nativeReady = listening;
        _continuousSubscription = _continuousEvents
            .receiveBroadcastStream()
            .listen(
              (event) {
                if (!current() || event is! Map) return;
                if (event['type'] == 'connected') {
                  if (!connected.isCompleted) connected.complete();
                } else if (event['type'] == 'result' &&
                    event['text'] is String) {
                  final words = event['text'] as String;
                  if (event['segmentEnded'] == true && onSegment != null) {
                    onSegment(words);
                  } else {
                    onResult(words, false);
                  }
                } else if (event['type'] == 'speech') {
                  onSpeech?.call();
                } else if (event['type'] == 'listening') {
                  if (!listening.isCompleted) listening.complete(true);
                  onStatus(true, null);
                } else if (event['type'] == 'unsupported') {
                  if (!listening.isCompleted) listening.complete(false);
                  onStatus(
                    false,
                    event['code'] == 1 || event['code'] == 2
                        ? speechNetworkUnavailable
                        : continuousSpeechUnavailable,
                  );
                }
              },
              onError: (Object _) {
                if (!listening.isCompleted) listening.complete(false);
                if (current()) onStatus(false, continuousSpeechUnavailable);
              },
            );
        try {
          await connected.future.timeout(const Duration(seconds: 3));
          final started = await _continuous.invokeMethod<bool>('start', {
            'locale': _arabicLocale,
          });
          if (current()) {
            if (started == true &&
                await listening.future.timeout(const Duration(seconds: 10))) {
              onStatus(true, null);
            } else {
              error = continuousSpeechUnavailable;
            }
          }
        } on PlatformException {
          error = continuousSpeechUnavailable;
        } on TimeoutException {
          error = continuousSpeechUnavailable;
        } finally {
          if (identical(_nativeReady, listening)) _nativeReady = null;
        }
        return;
      }
      await _speech.listen(
        onResult: (result) {
          if (current()) onResult(result.recognizedWords, result.finalResult);
        },
        listenOptions: SpeechListenOptions(
          localeId: _arabicLocale,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          listenFor: const Duration(minutes: 10),
          pauseFor: const Duration(minutes: 2),
        ),
      );
      if (current()) onStatus(_speech.isListening, null);
    });
    _lane = job.catchError((Object _) {
      error = 'التعرف الصوتي غير متاح؛ العدّ اليدوي متاح';
    });
    await _lane;
    return _owner == owner && _generation == generation ? error : null;
  }

  @override
  Future<void> cancel(Object owner) async {
    if (_owner != owner) return;
    _owner = null;
    _status = null;
    _generation++;
    final ready = _nativeReady;
    if (ready != null && !ready.isCompleted) ready.complete(false);
    final job = _lane.then((_) async {
      try {
        if (_nativeRunning) {
          _nativeRunning = false;
          await _continuous.invokeMethod<void>('stop');
        }
        await _continuousSubscription?.cancel();
        _continuousSubscription = null;
        await _speech.cancel();
      } finally {
        final session = _focusSession;
        _focusSession = null;
        if (session != null) await session.setActive(false);
      }
    });
    _lane = job.catchError((Object _) {});
    await _lane;
  }
}

String normalizeTasbihSpeech(String text) => text
    .toLowerCase()
    .replaceAll(
      RegExp(r'[\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]'),
      '',
    )
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[^\u0621-\u063a\u0641-\u064a0-9a-z]+'), ' ')
    .trim();

/// Count complete phrases from cumulative live hypotheses. A high-water mark
/// prevents partial, revised and final results from counting a phrase twice.
/// No transcript or microphone recording is persisted.
class TasbihVoice extends ChangeNotifier {
  TasbihVoice(this.speech);
  final TasbihSpeech speech;
  Object? _lease;
  Timer? _restart;
  Timer? _silenceTimer;
  bool _continuous = false;
  bool get requested => _continuous && _lease != null;
  bool active = false, starting = false, _disposed = false;
  String? message;
  Future<void> start(
    String phrase,
    Future<void> Function() increment, {
    bool continuous = false,
    VoidCallback? onMismatch,
    VoidCallback? onSilence,
  }) => _listen(
    phrase,
    (amount, current) async {
      for (var i = 0; i < amount && current(); i++) {
        await increment();
      }
    },
    continuous: continuous,
    onMismatch: onMismatch,
    onSilence: onSilence,
  );

  Future<void> playIdleReminder() {
    final input = speech;
    return input is DeviceTasbihSpeech
        ? input.idleReminder()
        : SystemSound.play(SystemSoundType.alert);
  }

  Future<void> startBatch(
    String phrase,
    Future<void> Function(int) submit, {
    bool continuous = false,
    VoidCallback? onMismatch,
    VoidCallback? onSilence,
  }) => _listen(
    phrase,
    (amount, _) => submit(amount),
    continuous: continuous,
    onMismatch: onMismatch,
    onSilence: onSilence,
  );

  Future<void> _listen(
    String phrase,
    Future<void> Function(int, bool Function()) submit, {
    bool continuous = false,
    VoidCallback? onMismatch,
    VoidCallback? onSilence,
  }) async {
    await stop();
    if (_disposed) return;
    final lease = Object();
    _lease = lease;
    _continuous = continuous;
    bool current() => !_disposed && _lease == lease;
    var reminded = false;
    void trackSilence({bool speechDetected = false}) {
      if (onSilence == null || !current()) return;
      if (speechDetected) {
        reminded = false;
        _silenceTimer?.cancel();
        _silenceTimer = null;
      }
      if (reminded || _silenceTimer != null) return;
      _silenceTimer = Timer(const Duration(minutes: 1), () {
        _silenceTimer = null;
        if (!current() || (!requested && !active)) return;
        reminded = true;
        onSilence();
      });
    }

    var cycleNumber = 0;
    late Future<void> Function() cycle;
    void restart(Duration delay) {
      if (!current() || !_continuous || _restart != null) return;
      active = false;
      starting = true;
      _restart = Timer(delay, () {
        _restart = null;
        if (current() && _continuous) unawaited(cycle());
      });
    }

    cycle = () async {
      final cycleId = ++cycleNumber;
      bool sameCycle() => current() && cycleId == cycleNumber;
      starting = true;
      message = null;
      notifyListeners();
      var delivered = false;
      var counted = 0;
      var totalCounted = 0;
      var finalizedMatches = 0;
      var lastSegment = '';
      var lastSpoken = '';
      var emptyBoundary = false;
      Future<void> counts = Future.value();
      final expected = normalizeTasbihSpeech(phrase).split(' ');
      void handleResult(
        String words,
        bool finalResult, {
        bool segmentEnded = false,
      }) {
        if (!sameCycle() || delivered) return;
        if (finalResult) delivered = true;
        final normalized = normalizeTasbihSpeech(words);
        if (normalized.isNotEmpty && normalized != lastSpoken) {
          trackSilence(speechDetected: true);
        }
        lastSpoken = normalized;
        final spoken = normalized.split(' ');
        // Some Android engines restart interim text for each utterance and
        // return only the last utterance as final. An empty boundary followed
        // by a fresh, incomplete prefix identifies that next utterance.
        if (normalized.isEmpty && counted > 0 && !finalResult) {
          emptyBoundary = true;
        } else if (normalized.isNotEmpty &&
            emptyBoundary &&
            !finalResult &&
            spoken.length < expected.length &&
            listEquals(spoken, expected.take(spoken.length).toList())) {
          counted = 0;
          emptyBoundary = false;
        }
        var matches = 0;
        for (var i = 0; i <= spoken.length - expected.length;) {
          if (listEquals(spoken.sublist(i, i + expected.length), expected)) {
            matches++;
            i += expected.length;
          } else {
            i++;
          }
        }
        // Results are cumulative within this recognition session. Reserve each
        // newly completed occurrence before scheduling persistence.
        final target = matches;
        final delta = target > counted ? target - counted : 0;
        if (target > counted) counted = target;
        totalCounted += delta;
        if (segmentEnded &&
            normalized.isNotEmpty &&
            normalized != lastSegment) {
          final segment =
              (lastSegment.isNotEmpty && normalized.startsWith('$lastSegment ')
                      ? normalized.substring(lastSegment.length + 1)
                      : normalized)
                  .split(' ');
          final incomplete =
              segment.length < expected.length &&
              listEquals(segment, expected.take(segment.length).toList());
          if (matches <= finalizedMatches && !incomplete) onMismatch?.call();
          finalizedMatches = matches;
          lastSegment = normalized;
        } else if (finalResult && normalized.isNotEmpty && totalCounted == 0) {
          onMismatch?.call();
        }
        counts = counts
            .then((_) async {
              if (delta > 0 && current()) await submit(delta, current);
            })
            .catchError((Object _) {
              if (!_disposed && _lease == lease) {
                message = 'تعذّر حفظ العدّ؛ جرّب مجددًا';
                notifyListeners();
              }
            });
        if (finalResult) {
          if (!continuous) unawaited(speech.cancel(lease));
          message = continuous
              ? null
              : totalCounted == 0
              ? 'لم أتعرف على الذكر المختار؛ اضغط الميكروفون للمحاولة'
              : 'تم التعرف على الذكر؛ اضغط الميكروفون للاستماع مجددًا';
          active = false;
          restart(const Duration(milliseconds: 350));
        }
        notifyListeners();
      }

      final error = await speech.start(
        lease,
        onResult: handleResult,
        onSegment: (words) => handleResult(words, false, segmentEnded: true),
        onSpeech: () {
          if (sameCycle()) trackSilence(speechDetected: true);
        },
        onStatus: (value, error) {
          if (!sameCycle()) return;
          active = value;
          message = error;
          if (error == continuousSpeechUnavailable ||
              error == speechNetworkUnavailable) {
            _continuous = false;
            _restart?.cancel();
            _restart = null;
            _silenceTimer?.cancel();
            _silenceTimer = null;
            starting = false;
            unawaited(speech.cancel(lease));
            notifyListeners();
            return;
          }
          if (value) {
            starting = false;
            trackSilence();
          } else if (!starting && !delivered) {
            restart(Duration(milliseconds: error == null ? 350 : 2000));
          }
          notifyListeners();
        },
      );
      if (!sameCycle()) return;
      starting = false;
      message = error ?? message;
      if (error != null) {
        _continuous = false;
        _silenceTimer?.cancel();
        _silenceTimer = null;
        await speech.cancel(lease);
      } else if (!active) {
        restart(const Duration(milliseconds: 350));
      }
      notifyListeners();
    };
    await cycle();
  }

  Future<void> stop() async {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _restart?.cancel();
    _restart = null;
    _continuous = false;
    final previous = _lease;
    _lease = null;
    active = false;
    starting = false;
    if (!_disposed) notifyListeners();
    if (previous != null) await speech.cancel(previous);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    super.dispose();
  }
}
