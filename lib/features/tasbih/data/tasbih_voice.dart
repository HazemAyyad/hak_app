import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract interface class TasbihSpeech {
  Future<String?> start(
    Object owner, {
    required void Function(String, bool) onResult,
    required void Function(bool, String?) onStatus,
  });
  Future<void> cancel(Object owner);
}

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
  @override
  Future<String?> start(
    Object owner, {
    required void Function(String, bool) onResult,
    required void Function(bool, String?) onStatus,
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
        onError: (_) => _status?.call(
          false,
          'تعذّر التعرف على الصوت؛ جرّب مجددًا أو عدّ يدويًا',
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
    final job = _lane.then((_) async {
      try {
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
  bool _continuous = false;
  bool get requested => _continuous && _lease != null;
  bool active = false, starting = false, _disposed = false;
  String? message;
  Future<void> start(String phrase, Future<void> Function() increment) =>
      _listen(phrase, (amount, current) async {
        for (var i = 0; i < amount && current(); i++) {
          await increment();
        }
      });

  Future<void> startBatch(
    String phrase,
    Future<void> Function(int) submit, {
    bool continuous = false,
  }) => _listen(phrase, (amount, _) => submit(amount), continuous: continuous);

  Future<void> _listen(
    String phrase,
    Future<void> Function(int, bool Function()) submit, {
    bool continuous = false,
  }) async {
    await stop();
    if (_disposed) return;
    final lease = Object();
    _lease = lease;
    _continuous = continuous;
    bool current() => !_disposed && _lease == lease;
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
      var emptyBoundary = false;
      Future<void> counts = Future.value();
      final expected = normalizeTasbihSpeech(phrase).split(' ');
      final error = await speech.start(
        lease,
        onStatus: (value, error) {
          if (!sameCycle()) return;
          active = value;
          message = error;
          if (value) {
            starting = false;
          } else if (!starting && !delivered) {
            restart(Duration(milliseconds: error == null ? 350 : 2000));
          }
          notifyListeners();
        },
        onResult: (words, finalResult) {
          if (!sameCycle() || delivered) return;
          if (finalResult) delivered = true;
          final normalized = normalizeTasbihSpeech(words);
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
          final target = matches.clamp(0, 50);
          final delta = (target - counted).clamp(0, 50);
          if (target > counted) counted = target;
          totalCounted += delta;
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
        },
      );
      if (!sameCycle()) return;
      starting = false;
      message = error ?? message;
      if (error != null) {
        _continuous = false;
        await speech.cancel(lease);
      } else if (!active) {
        restart(const Duration(milliseconds: 350));
      }
      notifyListeners();
    };
    await cycle();
  }

  Future<void> stop() async {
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
