import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'quran_audio_models.dart';
import 'quran_audio_focus.dart';
import 'quran_downloads.dart';
import 'quran_repository.dart';
import 'quran_playback_ownership.dart';
import 'quran_audio_labels.dart';
import '../../../core/localization/interface_messages.dart';

class QuranAudioHandler extends BaseAudioHandler with SeekHandler {
  QuranAudioHandler({AudioPlayer? player})
    : player =
          player ??
          AudioPlayer(
            useProxyForRequestHeaders: false,
            handleInterruptions: false,
          ) {
    this.player.playbackEventStream.listen(_broadcast);
    this.player.playerStateStream.listen((_) => _broadcast());
    this.player.sequenceStateStream.listen((_) => _broadcast());
    this.player.errorStream.listen((error) {
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.error,
          errorCode: error.code,
          errorMessage:
              'تعذّر تشغيل التلاوة؛ تحقق من الاتصال أو أعد تنزيل الملف',
        ),
      );
    });
  }
  final AudioPlayer player;
  late final audioFocus = QuranAudioFocus(player: player, resume: play);

  Future<void> setVolume(double volume) => audioFocus.setVolume(volume);

  final ownership = QuranPlaybackOwnership();
  int _loadGeneration = 0;
  bool _replacingSources = false;
  List<MediaItem> _items = [];
  static const _systemQueueSize = 40;
  int _queueOffset = 0;

  void _publishQueue(int index) {
    // The native media session receives a bounded window. The player still
    // holds the entire queue, including long ranges repeated multiple times.
    _queueOffset = index ~/ _systemQueueSize * _systemQueueSize;
    queue.add(_items.skip(_queueOffset).take(_systemQueueSize).toList());
  }

  AudioServiceRepeatMode _repeatMode = AudioServiceRepeatMode.none;
  void _broadcast([PlaybackEvent? event]) {
    if (_replacingSources) return;
    final currentEvent = event ?? player.playbackEvent;
    final index = currentEvent.currentIndex;
    if (index != null && index >= 0 && index < _items.length) {
      final queued = _items[index];
      final outsideWindow =
          index < _queueOffset || index >= _queueOffset + queue.value.length;
      final source = index < player.sequence.length
          ? player.sequence[index].tag
          : null;
      // The duration and index must come from the same playback event. Keeping
      // it in the queue also preserves it when returning to a loaded recording.
      if (source is MediaItem && source.id == queued.id) {
        final duration = currentEvent.duration;
        final current = duration != null && duration > Duration.zero
            ? queued.copyWith(duration: duration)
            : queued;
        _items[index] = current;
        if (outsideWindow || current.duration != queued.duration) {
          _publishQueue(index);
        }
        if (mediaItem.value?.id != current.id ||
            mediaItem.value?.duration != current.duration) {
          mediaItem.add(current);
        }
      }
    }
    final hasTrack = index != null && index >= 0 && index < _items.length;
    final isPlaying =
        player.playing && player.processingState != ProcessingState.completed;
    final controls = [
      if (hasTrack && player.hasPrevious) MediaControl.skipToPrevious,
      if (hasTrack) isPlaying ? MediaControl.pause : MediaControl.play,
      if (hasTrack && player.hasNext) MediaControl.skipToNext,
    ];
    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: {
          if (hasTrack) ...{
            MediaAction.seek,
            MediaAction.seekForward,
            MediaAction.seekBackward,
          },
        },
        androidCompactActionIndices: List.generate(controls.length, (i) => i),
        processingState: switch (player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: isPlaying,
        updatePosition: player.position,
        bufferedPosition: currentEvent.bufferedPosition,
        speed: player.speed,
        queueIndex: hasTrack ? index - _queueOffset : null,
        repeatMode: _repeatMode,
      ),
    );
  }

  Future<void> load(
    List<QuranAudioTrack> tracks,
    List<Uri> uris, {
    Duration initialPosition = Duration.zero,
    int start = 0,
    bool Function()? isCurrent,
    bool autoplay = true,
    bool Function()? canAutoplay,
    QuranRepository? repository,
    InterfaceMessages? messages,
  }) async {
    if (tracks.isEmpty || tracks.length != uris.length) {
      throw ArgumentError('A recording URI is required for every track');
    }
    RangeError.checkValidIndex(start, tracks, 'start');
    final generation = ++_loadGeneration;
    bool valid() =>
        generation == _loadGeneration && (isCurrent?.call() ?? true);
    // An idle state stops Android's media service. Keep it alive while
    // replacing sources so reciter switches do not tear down the session.
    await pause();
    if (!valid()) return;
    await setVolume(1);
    if (!valid()) return;
    _items = tracks.asMap().entries.map((entry) {
      final track = entry.value;
      final portrait = reciterPortrait(track.reciter);
      return MediaItem(
        id: '${track.id}#queue-${entry.key}',
        title: repository != null && messages != null
            ? audioTrackLabel(track, repository, messages)
            : track.title,
        artist: messages != null
            ? audioReciterLabel(track, messages)
            : track.reciter,
        displayTitle: repository != null && messages != null
            ? audioTrackLabel(track, repository, messages)
            : track.title,
        displaySubtitle: messages != null
            ? audioReciterLabel(track, messages)
            : track.reciter,
        artUri: portrait == null ? null : Uri.parse(portrait),
        isLive: false,
        extras: {
          for (final value in track.toJson().entries)
            if (value.value != null) value.key: value.value,
          'trackId': track.id,
        },
      );
    }).toList();
    _publishQueue(start);
    mediaItem.add(_items[start]);
    await player.setLoopMode(LoopMode.off);
    if (!valid()) return;
    _repeatMode = AudioServiceRepeatMode.none;
    _replacingSources = true;
    try {
      await player.setAudioSources(
        [
          for (var index = 0; index < uris.length; index++)
            if (tracks[index].isClipped)
              ClippingAudioSource(
                child: ProgressiveAudioSource(
                  uris[index],
                  options: const ProgressiveAudioSourceOptions(
                    androidExtractorOptions: AndroidExtractorOptions(
                      mp3Flags:
                          AndroidExtractorOptions.flagMp3EnableIndexSeeking,
                    ),
                    darwinAssetOptions: DarwinAssetOptions(
                      preferPreciseDurationAndTiming: true,
                    ),
                  ),
                ),
                start: Duration(milliseconds: tracks[index].clipStartMs!),
                end: Duration(milliseconds: tracks[index].clipEndMs!),
                tag: _items[index],
              )
            else
              AudioSource.uri(uris[index], tag: _items[index]),
        ],
        initialIndex: start,
        initialPosition: initialPosition,
      );
    } finally {
      if (generation == _loadGeneration) {
        _replacingSources = false;
        _broadcast();
      }
    }
    if (!valid() || !autoplay || canAutoplay?.call() == false) return;
    unawaited(
      play().catchError((Object error) {
        if (!valid()) return;
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.error,
            errorCode: 1,
            errorMessage: 'تعذّر تشغيل التلاوة',
          ),
        );
      }),
    );
  }

  void refreshInterfaceMetadata(
    List<QuranAudioTrack> tracks,
    QuranRepository repository,
    InterfaceMessages messages,
  ) {
    final byId = {for (final track in tracks) track.id: track};
    final updated = [
      for (final item in _items)
        if (byId[item.extras?['trackId']] case final track?)
          item.copyWith(
            title: audioTrackLabel(track, repository, messages),
            displayTitle: audioTrackLabel(track, repository, messages),
            artist: audioReciterLabel(track, messages),
            displaySubtitle: audioReciterLabel(track, messages),
          )
        else
          item,
    ];
    // MediaItem equality compares identity; a locale change intentionally keeps
    // the same identity while changing only display metadata.
    if (List.generate(updated.length, (index) => index).every((index) {
      final before = _items[index], after = updated[index];
      return before.title == after.title &&
          before.artist == after.artist &&
          before.displayTitle == after.displayTitle &&
          before.displaySubtitle == after.displaySubtitle;
    })) {
      return;
    }
    _items = updated;
    _publishQueue(_queueOffset);
    final current = mediaItem.value;
    for (final item in updated) {
      if (item.id == current?.id) {
        mediaItem.add(item);
        break;
      }
    }
  }

  @override
  Future<void> play() async {
    audioFocus.cancelResume();
    if (player.processingState == ProcessingState.completed) {
      await player.seek(Duration.zero, index: player.currentIndex);
    }
    await player.play();
  }

  @override
  Future<void> pause() {
    audioFocus.cancelResume();
    return player.pause();
  }

  @override
  Future<void> seek(Duration position) => player.seek(
    Duration(
      milliseconds: position.inMilliseconds.clamp(
        0,
        player.duration?.inMilliseconds ??
            mediaItem.value?.duration?.inMilliseconds ??
            (position.isNegative ? 0 : position.inMilliseconds),
      ),
    ),
  );
  @override
  Future<void> fastForward() =>
      seek(player.position + const Duration(seconds: 10));
  @override
  Future<void> rewind() => seek(player.position - const Duration(seconds: 10));
  @override
  Future<void> skipToNext() async {
    if (player.hasNext) await player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    if (player.hasPrevious) await player.seekToPrevious();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < queue.value.length) {
      await player.seek(Duration.zero, index: _queueOffset + index);
    }
  }

  @override
  Future<void> setSpeed(double speed) => player.setSpeed(speed);
  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _repeatMode = repeatMode;
    await player.setLoopMode(switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => LoopMode.all,
      _ => LoopMode.off,
    });
    _broadcast();
  }

  @override
  Future<void> stop() async {
    audioFocus.cancelResume();
    ++_loadGeneration;
    _replacingSources = false;
    await seekForward(false);
    await player.stop();
    await super.stop();
  }
}

class QuranMedia extends ChangeNotifier {
  QuranMedia({
    required this.repository,
    required this.preferences,
    QuranDownloads? downloads,
    this.storageKey = 'quran.audio.v1',
    this.handlerFactory,
    this.requireLocal = false,
    this.progressScope,
  }) : downloads = downloads ?? QuranDownloads() {
    this.downloads.addListener(_notify);
  }
  final QuranRepository Function() repository;
  final SharedPreferences Function() preferences;
  final String storageKey;
  final QuranDownloads downloads;
  final bool requireLocal;
  final String Function()? progressScope;
  String get _progressKey =>
      '$storageKey.progress.${progressScope?.call() ?? "local"}';
  String? _playingKey;
  String? _lastWritten;
  ({QuranAudioTrack track, Duration position, bool reading})?
  get savedPlayback {
    if (!requireLocal || catalog == null) return null;
    try {
      final raw = preferences().getString(_progressKey);
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final source = catalog!.approvedRecitations.firstWhere(
        (r) => r.id == data['source'],
      );
      final track = source.track(
        repository(),
        data['surah'] as int,
        ayah: data['ayah'] as int?,
      );
      return (
        track: track,
        position: Duration(milliseconds: data['ms'] as int),
        reading: data['reading'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  void savePlayback({bool force = false}) {
    if (!requireLocal ||
        !ownsPlayback ||
        loading ||
        _playingKey != _progressKey) {
      return;
    }
    final track = current;
    if (track == null || track.recitation == 'qurancom:word') return;
    final ms = position.inMilliseconds;
    if (ms < 0 || handler!.player.processingState == ProcessingState.idle) {
      return;
    }
    final stamp = '${track.id}:${ms ~/ 3000}';
    if (!force && _lastWritten == stamp) return;
    _lastWritten = stamp;
    unawaited(
      preferences().setString(
        _progressKey,
        jsonEncode({
          'source': track.recitation,
          'surah': track.surah,
          'ayah': track.ayah,
          'ms': handler!.player.processingState == ProcessingState.completed
              ? 0
              : ms,
          'reading': readingSession,
        }),
      ),
    );
  }

  Future<void> resumeSaved() async {
    final saved = savedPlayback;
    if (saved == null) return;
    final track = saved.track;
    final source = catalog!.approvedRecitations.firstWhere(
      (r) => r.id == track.recitation,
    );
    await select(source);
    await _playSelection(
      () {
        if (track.ayah == null) return _chapterQueue(source, track.surah);
        final end = saved.reading
            ? repository().surah(track.surah).ayahCount
            : track.ayah!;
        return (
          tracks: [
            for (var a = track.ayah!; a <= end; a++)
              source.track(repository(), track.surah, ayah: a),
          ],
          start: 0,
        );
      },
      reading: saved.reading,
      initialPosition: saved.position,
    );
  }

  Future<bool> Function(List<QuranAudioTrack>, bool Function())?
  requestDownload;
  final Future<QuranAudioHandler> Function()? handlerFactory;
  InterfaceMessages _messages = InterfaceMessages.bundled('ar');
  void setInterfaceMessages(InterfaceMessages messages) {
    if (_messages.code == messages.code &&
        mapEquals(_messages.strings, messages.strings)) {
      return;
    }
    _messages = messages;
    scheduleMicrotask(() {
      if (!_disposed && identical(_messages, messages) && ownsPlayback) {
        handler!.refreshInterfaceMetadata(
          playingTracks,
          repository(),
          messages,
        );
      }
    });
  }

  QuranAudioCatalog? catalog;
  QuranAudioHandler? handler;
  static Future<QuranAudioHandler>? _sharedHandler;
  Future<void>? _initialization;
  Future<QuranAudioHandler>? _handlerInitialization;
  final subscriptions = <StreamSubscription<dynamic>>[];
  final favorites = <String>{};
  String _preferredChapter = 'mp3quran:118',
      _preferredVerse = 'everyayah:husary';
  String get selectedChapter =>
      catalog == null ? _preferredChapter : selection().id;
  String get selectedVerse =>
      catalog == null ? _preferredVerse : selection(verse: true).id;
  String? error;
  bool loading = false, _disposed = false;
  int _generation = 0;
  bool _lostOwnership = false;
  int get playbackSession => _generation;
  Timer? _timer;
  Timer? _fade;
  StreamSubscription<PlaybackEvent>? _endSubscription;
  StreamSubscription<Duration>? _endPositionSubscription;
  bool _endVolumeWriting = false, _endFading = false;
  int _timerGeneration = 0;
  int? _endIndex;
  int? _endStartIndex;
  Duration? _endDuration;
  bool fadeTimer = false;
  bool get sleepTimerActive => stopAt != null || _endIndex != null;
  bool get stoppingAfterSurah => _endIndex != null;
  DateTime? stopAt;
  AudioServiceRepeatMode repeat = AudioServiceRepeatMode.none;
  double _preferredSpeed = 1;
  List<QuranAudioTrack> playingTracks = [];
  bool _readingSession = false;
  bool get readingSession => _readingSession && current?.ayah != null;
  bool get ownsPlayback =>
      !_disposed &&
      handler != null &&
      (handler!.ownership.owns(this) ||
          !_lostOwnership && handler!.ownership.unclaimed);
  QuranAudioTrack? _pendingTrack;
  ({List<QuranAudioTrack> tracks, int start})? _pendingSelection;
  QuranAudioTrack? get current {
    if (loading && _pendingTrack != null) return _pendingTrack;
    if (!ownsPlayback) return null;
    final item = handler?.mediaItem.value;
    final id = item?.extras?['trackId'] ?? item?.id;
    final found = playingTracks.where((track) => track.id == id);
    return found.isEmpty ? null : found.first;
  }

  bool get playing =>
      ownsPlayback && (handler?.playbackState.value.playing ?? false);
  double get speed => ownsPlayback ? handler!.player.speed : _preferredSpeed;
  Duration get position =>
      ownsPlayback ? handler!.player.position : Duration.zero;
  Duration? get duration => ownsPlayback
      ? handler?.player.duration ?? handler?.mediaItem.value?.duration
      : null;
  bool get buffering =>
      loading ||
      (ownsPlayback &&
          (handler?.player.processingState == ProcessingState.loading ||
              handler?.player.processingState == ProcessingState.buffering));
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void refreshPublishedSources() => _notify();

  Future<void> initialize() => _initialization ??= _load();
  Future<void> _load() async {
    try {
      catalog ??= await QuranAudioCatalog.load();
      await downloads.initialize();
      _readPreferences();
      // A temporarily hidden source must not replace a saved preference.
      // selection() resolves a playable fallback without writing to disk.
    } catch (_) {
      error = 'تعذّر تحميل قائمة التلاوات';
      _initialization = null;
      rethrow;
    } finally {
      _notify();
    }
  }

  void reloadSavedPreferences() {
    _readPreferences();
    _notify();
  }

  void _readPreferences() {
    _preferredChapter = 'mp3quran:118';
    _preferredVerse = 'everyayah:husary';
    _preferredSpeed = 1;
    favorites.clear();
    try {
      final raw = preferences().getString(storageKey);
      if (raw == null) return;
      final state = jsonDecode(raw) as Map<String, dynamic>;
      _preferredChapter = state['chapter'] as String? ?? _preferredChapter;
      _preferredVerse = state['verse'] as String? ?? _preferredVerse;
      _preferredSpeed = ((state['speed'] as num?)?.toDouble() ?? 1).clamp(
        .5,
        2,
      );
      favorites.addAll((state['favorites'] as List? ?? []).whereType<String>());
    } catch (_) {
      /* Keep available defaults. */
    }
  }

  QuranRecitation selection({bool verse = false}) =>
      catalog!.approvedRecitations.firstWhere(
        (r) =>
            r.verseAudio == verse &&
            r.id == (verse ? _preferredVerse : _preferredChapter),
        orElse: () => catalog!.approvedRecitations.firstWhere(
          (r) => r.verseAudio == verse,
        ),
      );
  Future<void> select(QuranRecitation recitation) async {
    if (recitation.verseAudio) {
      _preferredVerse = recitation.id;
    } else {
      _preferredChapter = recitation.id;
    }
    await _persist();
    _notify();
  }

  Future<void> switchReciter(QuranRecitation recitation) async {
    final generation = _generation;
    await select(recitation);
    final track = current;
    if (_disposed ||
        generation != _generation ||
        track == null ||
        track.recitation == recitation.id ||
        track.recitation == 'qurancom:word' ||
        (track.ayah != null) != recitation.verseAudio ||
        !recitation.chapters.contains(track.surah) ||
        (recitation.verseAudio ? selectedVerse : selectedChapter) !=
            recitation.id) {
      return;
    }
    if (!recitation.verseAudio) {
      await _playChapterWith(
        recitation,
        track.surah,
        autoplay: playing || loading,
      );
      return;
    }

    final repo = repository();
    final wasReading = readingSession;
    final activeIndex = loading
        ? _pendingSelection?.start ?? -1
        : handler?.player.currentIndex ?? -1;
    final oldQueue = loading
        ? _pendingSelection?.tracks ?? const []
        : playingTracks;
    if (activeIndex >= 0 &&
        activeIndex < oldQueue.length &&
        oldQueue[activeIndex].id == track.id) {
      await _playSelection(
        () => (
          tracks: [
            for (final item in oldQueue)
              recitation.track(repo, item.surah, ayah: item.ayah),
          ],
          start: activeIndex,
        ),
        reading: wasReading,
        autoplay: playing || loading,
      );
    } else if (repo.byKey['${track.surah}:${track.ayah}'] case final verse?) {
      if (wasReading) {
        await playReadingFrom(verse);
      } else {
        await playVerse(verse);
      }
    }
  }

  Future<void> toggleFavorite(String id) async {
    if (!favorites.remove(id)) favorites.add(id);
    await _persist();
    _notify();
  }

  Future<void> _persist() async {
    await preferences().setString(
      storageKey,
      jsonEncode({
        'chapter': _preferredChapter,
        'verse': _preferredVerse,
        'favorites': favorites.toList(),
        'speed': _preferredSpeed,
      }),
    );
  }

  Future<QuranAudioHandler> _audioHandler() async {
    if (_disposed) throw StateError('Audio facade disposed');
    if (handler case final existing?) return existing;
    try {
      return await (_handlerInitialization ??= _connectAudioHandler());
    } catch (_) {
      _handlerInitialization = null;
      rethrow;
    }
  }

  Future<QuranAudioHandler> _connectAudioHandler() async {
    final factory = handlerFactory;
    if (factory != null) {
      final audio = await factory();
      if (_disposed) throw StateError('Audio facade disposed');
      return handler = audio;
    }
    final initialization = _sharedHandler ??=
        AudioService.init<QuranAudioHandler>(
          builder: QuranAudioHandler.new,
          config: AudioServiceConfig(
            androidNotificationChannelId: 'com.haqfoundation.haq_app.quran',
            androidNotificationChannelName: _messages.text(
              'quran.audioNotificationChannel',
            ),
            androidNotificationIcon: 'drawable/ic_quran_notification',
            notificationColor: Color(0xFF006570),
            androidNotificationOngoing: false,
            androidStopForegroundOnPause: false,
          ),
        );
    final QuranAudioHandler audio;
    try {
      audio = await initialization;
    } catch (_) {
      if (identical(_sharedHandler, initialization)) _sharedHandler = null;
      rethrow;
    }
    if (_disposed) throw StateError('Audio facade disposed');
    final session = await AudioSession.instance;
    await audio.audioFocus.connect(session);
    if (_disposed) throw StateError('Audio facade disposed');
    handler = audio;
    subscriptions.add(
      handler!.playbackState.listen((state) {
        if (ownsPlayback) error = state.errorMessage;
        if (!state.playing) savePlayback(force: true);
        _notify();
      }),
    );
    subscriptions.add(handler!.mediaItem.listen((_) => _notify()));
    subscriptions.add(
      handler!.player
          .createPositionStream(
            minPeriod: const Duration(milliseconds: 250),
            maxPeriod: const Duration(milliseconds: 500),
          )
          .listen((_) {
            savePlayback();
            _notify();
          }),
    );
    subscriptions.add(handler!.player.durationStream.listen((_) => _notify()));
    subscriptions.add(handler!.player.speedStream.listen((_) => _notify()));
    return handler!;
  }

  Future<void> playTracks(List<QuranAudioTrack> tracks, {int start = 0}) async {
    if (tracks.isEmpty || start < 0 || start >= tracks.length) {
      throw ArgumentError('A valid nonempty recording queue is required');
    }
    return _playSelection(() {
      // Saved download entries can still contain a retired recording URL.
      // Resolve verse/chapter identities against this app's current catalog
      // before choosing a local file, so old downloads cannot mask an update.
      final current = {for (final row in catalog!.recitations) row.id: row};
      return (
        tracks: tracks.map((track) {
          final reciter = current[track.recitation];
          if (!track.isCatalogRecitation ||
              reciter == null ||
              (reciter.verseAudio && track.ayah == null)) {
            return track;
          }
          return reciter.track(repository(), track.surah, ayah: track.ayah);
        }).toList(),
        start: start,
      );
    }, pending: tracks[start]);
  }

  Future<void> _playSelection(
    ({List<QuranAudioTrack> tracks, int start}) Function() select, {
    QuranAudioTrack? pending,
    Duration initialPosition = Duration.zero,
    bool reading = false,
    bool autoplay = true,
  }) async {
    savePlayback(force: true);
    final progressKey = _progressKey;
    final generation = ++_generation;
    _pendingTrack = pending;
    _pendingSelection = null;
    loading = true;
    error = null;
    _notify();
    try {
      await initialize();
      if (generation != _generation || _disposed) return;
      final selection = select();
      final (:tracks, :start) = selection;
      _pendingSelection = selection;
      _pendingTrack = tracks[start];
      _notify();
      bool currentRequest() => generation == _generation && !_disposed;
      final local = <String, Uri>{};
      if (requireLocal) {
        final missing = <QuranAudioTrack>[];
        for (final track in {for (final t in tracks) t.downloadId: t}.values) {
          final file = await downloads.localFile(
            track,
            verify: track.downloadId == tracks[start].downloadId,
          );
          if (!currentRequest()) return;
          if (file == null) {
            missing.add(track);
          } else {
            local[track.downloadId] = file.uri;
          }
        }
        if (missing.isNotEmpty) {
          final prompt = requestDownload;
          if (prompt == null) throw StateError('حمّل التلاوة قبل الاستماع');
          if (!await prompt(missing, currentRequest) || !currentRequest()) {
            return;
          }
        }
      }
      final audio = await _audioHandler();
      if (generation != _generation || _disposed) return;
      audio.ownership.claim(this, _lostPlayback);
      _cancelSleep(restore: true);
      _lostOwnership = false;
      final uris = <Uri>[];
      for (var index = 0; index < tracks.length; index++) {
        if (generation != _generation || _disposed || !ownsPlayback) return;
        final track = tracks[index];
        final uri =
            local[track.downloadId] ??
            (await downloads.localFile(track, verify: index == start))?.uri;
        if (requireLocal && uri == null) {
          throw StateError('لم يكتمل تحميل التلاوة');
        }
        uris.add(uri ?? Uri.parse(track.url));
      }
      if (generation != _generation || _disposed || !ownsPlayback) return;
      await audio.ownership.run(this, () async {
        if (generation != _generation || _disposed) return;
        _readingSession = reading;
        _playingKey = progressKey;
        _lastWritten = null;
        playingTracks = List.unmodifiable(tracks);
        repeat = AudioServiceRepeatMode.none;
        await audio.load(
          tracks,
          uris,
          initialPosition: initialPosition,
          start: start,
          autoplay: autoplay,
          canAutoplay: handlerFactory == null
              ? () {
                  final state = WidgetsBinding.instance.lifecycleState;
                  return state == null ||
                      state == AppLifecycleState.resumed ||
                      state == AppLifecycleState.inactive;
                }
              : null,
          repository: repository(),
          messages: _messages,
          isCurrent: () =>
              generation == _generation && !_disposed && ownsPlayback,
        );
        if (ownsPlayback) {
          audio.refreshInterfaceMetadata(
            playingTracks,
            repository(),
            _messages,
          );
          await audio.setSpeed(_preferredSpeed);
        }
      });
    } catch (failure) {
      if (generation == _generation) {
        error = failure is StateError
            ? failure.message
            : 'تعذّر تشغيل التلاوة؛ تحقق من الاتصال وأعد المحاولة';
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        _pendingTrack = null;
        _pendingSelection = null;
        _notify();
      }
    }
  }

  Future<void> playChapter(int surah) =>
      _playSelection(() => _chapterQueue(selection(), surah));

  Future<void> _playChapterWith(
    QuranRecitation recitation,
    int surah, {
    required bool autoplay,
  }) => _playSelection(
    () => _chapterQueue(recitation, surah),
    autoplay: autoplay,
  );

  ({List<QuranAudioTrack> tracks, int start}) _chapterQueue(
    QuranRecitation recitation,
    int surah,
  ) {
    final ids = recitation.chapters.toList()..sort();
    if (requireLocal && ids.contains(surah)) {
      // Keep adjacent downloaded chapters for continuous offline playback.
      bool ready(int id) =>
          downloads
              .entries[recitation.track(repository(), id).downloadId]
              ?.state ==
          QuranDownloadState.complete;
      var first = ids.indexOf(surah), last = first;
      while (first > 0 && ready(ids[first - 1])) {
        first--;
      }
      while (last + 1 < ids.length && ready(ids[last + 1])) {
        last++;
      }
      ids.removeRange(last + 1, ids.length);
      ids.removeRange(0, first);
    }
    if (!ids.contains(surah)) {
      throw StateError('هذه السورة غير متاحة في التلاوة المختارة');
    }
    final repo = repository();
    return (
      tracks: ids.map((id) => recitation.track(repo, id)).toList(),
      start: ids.indexOf(surah),
    );
  }

  Future<void> playVerse(
    QuranVerse verse, {
    int? endAyah,
    int repeats = 1,
    bool followReading = false,
  }) => _playSelection(() {
    final recitation = selection(verse: true);
    final end = (endAyah ?? verse.ayah).clamp(
      verse.ayah,
      repository().surah(verse.surah).ayahCount,
    );
    final tracks = [
      for (var count = 0; count < repeats.clamp(1, 10); count++)
        for (var ayah = verse.ayah; ayah <= end; ayah++)
          recitation.track(repository(), verse.surah, ayah: ayah),
    ];
    return (tracks: tracks, start: 0);
  }, reading: followReading);

  /// A reading session has a track identity for every ayah, so the reader can
  /// follow it without guessing timestamps in a complete-surah recording.
  Future<void> playReadingFrom(QuranVerse verse) => playVerse(
    verse,
    endAyah: repository().surah(verse.surah).ayahCount,
    followReading: true,
  );

  Future<void> playWord(String key, int position, String audioUrl) async {
    final uri = Uri.parse('https://audio.qurancdn.com/').resolve(audioUrl);
    if (uri.host != 'audio.qurancdn.com' || !audioUrl.startsWith('wbw/')) {
      throw ArgumentError('Invalid word recording');
    }
    final verse = repository().byKey[key]!;
    await playTracks([
      QuranAudioTrack(
        id: 'word:$key:$position',
        recitation: 'qurancom:word',
        reciter: 'نطق الكلمة • Quran.com',
        title:
            'سورة ${repository().surah(verse.surah).name} • الآية ${verse.ayah}',
        surah: verse.surah,
        ayah: verse.ayah,
        url: uri.toString(),
        version: 'wbw-v1',
        quality: 'نطق الكلمة',
      ),
    ]);
  }

  Future<void> toggle() async {
    if (!ownsPlayback) return;
    try {
      if (playing) {
        await _control(handler!.pause);
      } else {
        unawaited(
          _control(() async {
            unawaited(
              handler!.play().catchError((Object _) {
                if (!ownsPlayback || _disposed) return;
                error = 'تعذّر استئناف التشغيل';
                _notify();
              }),
            );
          }),
        );
      }
    } catch (_) {
      error = 'تعذّر تغيير حالة التشغيل';
      _notify();
    }
  }

  Future<void> seek(Duration value) async {
    if (ownsPlayback) {
      await _control(() => handler!.seek(value));
      savePlayback(force: true);
    }
  }

  Future<void> skip(int delta) async {
    if (ownsPlayback) {
      if (delta > 0) {
        await _control(handler!.skipToNext);
      } else {
        await _control(handler!.skipToPrevious);
      }
    }
  }

  Future<void> selectQueueTrack(int index) async {
    final session = playbackSession;
    await _control(() async {
      if (session != playbackSession ||
          loading ||
          index < 0 ||
          index >= playingTracks.length) {
        return;
      }
      await handler!.player.seek(Duration.zero, index: index);
    });
  }

  Future<void> setSpeed(double value) async {
    _preferredSpeed = value.clamp(.5, 2);
    await _control(() => handler!.setSpeed(_preferredSpeed));
    await _persist();
    _notify();
  }

  Future<void> setRepeat(AudioServiceRepeatMode value) async {
    if (value != AudioServiceRepeatMode.none && stoppingAfterSurah) {
      _cancelSleep(restore: true);
    }
    repeat = value;
    await _control(() => handler!.setRepeatMode(value));
    _notify();
  }

  void setTimer(Duration? duration) {
    _cancelSleep(restore: true);
    if (!ownsPlayback || duration == null || duration <= Duration.zero) {
      _notify();
      return;
    }
    final generation = _timerGeneration;
    stopAt = DateTime.now().add(duration);
    final fadeDuration = fadeTimer
        ? Duration(milliseconds: duration.inMilliseconds.clamp(0, 5000))
        : Duration.zero;
    _timer = Timer(
      duration - fadeDuration,
      () => _finishSleep(generation, fadeDuration),
    );
    _notify();
  }

  void setTimerFade(bool value) {
    fadeTimer = value;
    final deadline = stopAt;
    if (deadline != null) setTimer(deadline.difference(DateTime.now()));
    if (!value && _endFading && ownsPlayback) {
      _endFading = false;
      unawaited(
        _control(() => handler!.setVolume(1)).catchError((Object _) {}),
      );
    }
    _notify();
  }

  void _cancelSleep({bool restore = false}) {
    _timerGeneration++;
    _timer?.cancel();
    _fade?.cancel();
    _timer = null;
    final wasFading = _fade != null || _endFading;
    _endFading = false;
    _fade = null;
    unawaited(_endSubscription?.cancel());
    _endSubscription = null;
    unawaited(_endPositionSubscription?.cancel());
    _endPositionSubscription = null;
    stopAt = null;
    _endIndex = null;
    _endStartIndex = null;
    _endDuration = null;
    if (restore && wasFading && ownsPlayback) {
      unawaited(
        _control(() => handler!.setVolume(1)).catchError((Object _) {}),
      );
    }
  }

  void _finishSleep(int generation, Duration fadeDuration) {
    if (_disposed || generation != _timerGeneration || !ownsPlayback) return;
    if (fadeDuration == Duration.zero) {
      unawaited(_pauseForSleep(generation));
      return;
    }
    var tick = 0;
    final steps = (fadeDuration.inMilliseconds / 100).ceil().clamp(1, 50);
    bool writing = false;
    _fade = Timer.periodic(
      Duration(milliseconds: (fadeDuration.inMilliseconds / steps).ceil()),
      (timer) async {
        tick++;
        if (_disposed || generation != _timerGeneration || !ownsPlayback) {
          timer.cancel();
          return;
        }
        if (tick >= steps) {
          timer.cancel();
          await _pauseForSleep(generation);
          return;
        }
        if (writing) return;
        writing = true;
        try {
          await _control(() async {
            if (generation == _timerGeneration) {
              await handler!.setVolume((1 - tick / steps).clamp(0, 1));
            }
          });
        } catch (_) {
          if (generation == _timerGeneration) error = 'تعذّر تلاشي الصوت';
        } finally {
          writing = false;
        }
      },
    );
  }

  Future<void> _pauseForSleep(int generation) async {
    if (_disposed || generation != _timerGeneration || !ownsPlayback) return;
    try {
      await _control(() async {
        if (generation != _timerGeneration) return;
        await handler!.pause();
        if (generation == _timerGeneration && ownsPlayback) {
          await handler!.setVolume(1);
        }
      });
    } catch (_) {
      if (ownsPlayback) error = 'تعذّر إيقاف التشغيل';
    }
    if (generation == _timerGeneration) {
      _cancelSleep();
      _notify();
    }
  }

  void setTimerAfterSurah() {
    _cancelSleep(restore: true);
    final index = handler?.player.currentIndex;
    if (!ownsPlayback || index == null || index >= playingTracks.length) {
      _notify();
      return;
    }
    final surah = playingTracks[index].surah;
    // A stop boundary must be reachable even when the user previously looped
    // one verse. A later explicit repeat selection cancels this boundary.
    repeat = AudioServiceRepeatMode.none;
    unawaited(
      _control(
        () => handler!.setRepeatMode(AudioServiceRepeatMode.none),
      ).catchError((Object _) {}),
    );
    var end = index;
    // For non-Quran recordings the boundary is the current recording.
    if (surah > 0) {
      while (end + 1 < playingTracks.length &&
          playingTracks[end + 1].surah == surah) {
        end++;
      }
    }
    _endStartIndex = index;
    _endIndex = end;
    final generation = _timerGeneration;
    _endPositionSubscription = handler!.player.positionStream.listen((
      position,
    ) {
      if (!ownsPlayback ||
          generation != _timerGeneration ||
          _endIndex == null ||
          handler!.player.currentIndex != _endIndex) {
        return;
      }
      final duration = handler!.player.duration;
      if (duration != null) _endDuration = duration;
      if (fadeTimer &&
          duration != null &&
          duration > Duration.zero &&
          handler!.player.playing &&
          !_endVolumeWriting) {
        final remaining = duration - position;
        if (remaining <= const Duration(seconds: 5)) {
          _endVolumeWriting = true;
          _endFading = true;
          unawaited(
            _control(() async {
                  if (generation == _timerGeneration) {
                    await handler!.setVolume(
                      (remaining.inMilliseconds / 5000).clamp(0, 1),
                    );
                  }
                })
                .catchError((Object _) {})
                .whenComplete(() => _endVolumeWriting = false),
          );
        }
      }
      if (duration != null &&
          duration > Duration.zero &&
          position >= duration) {
        _finishSleep(generation, Duration.zero);
      }
    });
    _endSubscription = handler!.player.playbackEventStream.listen((event) {
      if (!ownsPlayback ||
          generation != _timerGeneration ||
          _endIndex == null) {
        return;
      }
      final index = event.currentIndex;
      if (index == _endIndex && event.duration != null) {
        _endDuration = event.duration;
      }
      if (index != null &&
          (index > _endIndex! ||
              index < _endStartIndex! ||
              event.processingState == ProcessingState.completed ||
              index == _endIndex &&
                  event.duration != null &&
                  event.duration! > Duration.zero &&
                  event.updatePosition >= event.duration!)) {
        final boundary = _endIndex!, duration = _endDuration;
        // Clear the listener before seek emits another event. Serial ownership
        // ensures this boundary cannot pause a later owner's recording.
        _endIndex = null;
        unawaited(_endSubscription?.cancel());
        _endSubscription = null;
        unawaited(
          _control(() async {
                if (generation != _timerGeneration) return;
                await handler!.pause();
                if (generation != _timerGeneration || !ownsPlayback) return;
                await handler!.setVolume(1);
                await handler!.player.seek(
                  duration ?? Duration.zero,
                  index: boundary,
                );
              })
              .then((_) {
                if (generation == _timerGeneration) {
                  _cancelSleep();
                  _notify();
                }
              })
              .catchError((Object _) {
                if (ownsPlayback && generation == _timerGeneration) {
                  _cancelSleep();
                  error = 'تعذّر إيقاف التشغيل بعد السورة';
                  _notify();
                }
              }),
        );
      }
    });
    _notify();
  }

  Future<void> stop() async {
    savePlayback(force: true);
    ++_generation;
    loading = false;
    _pendingTrack = null;
    _pendingSelection = null;
    _cancelSleep(restore: true);
    playingTracks = [];
    error = null;
    _notify();
    await _control(() => handler!.stop());
  }

  @override
  void dispose() {
    savePlayback(force: true);
    _cancelSleep(restore: true);
    _disposed = true;
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
    downloads.removeListener(_notify);
    downloads.dispose();
    handler?.ownership.release(this);
    super.dispose();
  }

  void _lostPlayback() {
    _lostOwnership = true;
    _pendingTrack = null;
    _pendingSelection = null;
    ++_generation;
    _cancelSleep();
    loading = false;
    playingTracks = [];
    error = null;
    _notify();
  }

  Future<void> _control(Future<void> Function() command) async {
    if (!ownsPlayback || _disposed) return;
    final audio = handler!;
    if (audio.ownership.unclaimed) audio.ownership.claim(this, _lostPlayback);
    await audio.ownership.run(this, command);
  }
}
