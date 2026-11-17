import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/quran/data/quran_audio.dart';

import 'quran_audio_handler_test.dart' as fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late fixture.TestAudioPlayer player;
  late QuranAudioHandler handler;
  late StreamController<AudioInterruptionEvent> interruptions;
  late StreamController<void> noisy;

  setUp(() async {
    player = fixture.TestAudioPlayer();
    handler = QuranAudioHandler(player: player);
    interruptions = StreamController<AudioInterruptionEvent>(sync: true);
    noisy = StreamController<void>(sync: true);
    await handler.audioFocus.listen(
      interruptions: interruptions.stream,
      becomingNoisy: noisy.stream,
    );
    final track = fixture.recording('notification');
    await handler.load([track], [Uri.parse(track.url)]);
  });

  tearDown(() async {
    await handler.audioFocus.close();
    await interruptions.close();
    await noisy.close();
    await player.dispose();
  });

  Future<void> interrupt(bool begin, AudioInterruptionType type) async {
    interruptions.add(AudioInterruptionEvent(begin, type));
    await Future<void>.delayed(Duration.zero);
  }

  test('notification lowers volume while recitation keeps advancing', () async {
    player.emit(index: 0, position: const Duration(seconds: 10));
    await interrupt(true, AudioInterruptionType.duck);
    expect(player.playing, isTrue);
    expect(handler.playbackState.value.playing, isTrue);
    expect(player.volume, .25);

    player.emit(index: 0, position: const Duration(seconds: 12));
    await interrupt(false, AudioInterruptionType.duck);
    expect(player.playing, isTrue);
    expect(player.position, const Duration(seconds: 12));
    expect(player.seeks, isEmpty);
    expect(player.volume, 1);
  });

  test('repeated notifications do not compound or amplify volume', () async {
    await handler.setVolume(.6);
    await interrupt(true, AudioInterruptionType.duck);
    await interrupt(true, AudioInterruptionType.duck);
    expect(player.volume, closeTo(.15, .0001));
    await interrupt(false, AudioInterruptionType.duck);
    await interrupt(false, AudioInterruptionType.duck);
    expect(player.volume, .6);
  });

  test('notification ending preserves the current sleep fade volume', () async {
    await interrupt(true, AudioInterruptionType.duck);
    await handler.setVolume(.2);
    expect(player.volume, .05);
    await interrupt(false, AudioInterruptionType.duck);
    expect(player.volume, .2);
  });

  test('pausing during a notification does not resume at its end', () async {
    await interrupt(true, AudioInterruptionType.duck);
    await handler.pause();
    await interrupt(false, AudioInterruptionType.duck);
    expect(player.playing, isFalse);
    expect(player.volume, 1);
  });

  test('calls pause and resume recitation from the same position', () async {
    player.emit(index: 0, position: const Duration(seconds: 14));
    await interrupt(true, AudioInterruptionType.pause);
    expect(player.playing, isFalse);
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isTrue);
    expect(player.position, const Duration(seconds: 14));
    expect(player.seeks, isEmpty);
  });

  test('a call does not start recitation that was already paused', () async {
    await handler.pause();
    await interrupt(true, AudioInterruptionType.pause);
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isFalse);
  });

  test('manual pause or stop cancels resumption after a call', () async {
    await interrupt(true, AudioInterruptionType.pause);
    await handler.pause();
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isFalse);

    await handler.play();
    await interrupt(true, AudioInterruptionType.pause);
    await handler.stop();
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isFalse);
  });

  test('permanent focus loss does not resume on later focus gain', () async {
    await interrupt(true, AudioInterruptionType.pause);
    await interrupt(true, AudioInterruptionType.unknown);
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isFalse);
  });

  test('unplugging headphones pauses and cancels pending resumption', () async {
    noisy.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(player.playing, isFalse);

    await handler.play();
    await interrupt(true, AudioInterruptionType.pause);
    noisy.add(null);
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isFalse);
  });

  test('a call during ducking restores volume when focus returns', () async {
    await interrupt(true, AudioInterruptionType.duck);
    await interrupt(true, AudioInterruptionType.pause);
    expect(player.playing, isFalse);
    await interrupt(false, AudioInterruptionType.pause);
    expect(player.playing, isTrue);
    expect(player.volume, 1);
  });
}
