import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/localization/interface_messages.dart';
import 'package:haq_app/features/quran/data/quran_audio.dart';
import 'package:haq_app/features/quran/data/bundled_mushaf.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_host.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf.dart';
import 'package:haq_app/features/quran/presentation/quran_widgets.dart';
import 'package:haq_app/main.dart';
import 'quran_reader_interaction_test.dart' show ReaderContent, ReaderPages;
import 'support/completed_section_guides.dart';

// Platform track changes are emitted independently of scrolling and selection.
class FollowingMedia extends QuranMedia {
  FollowingMedia(QuranRepository repo, SharedPreferences prefs)
    : super(repository: () => repo, preferences: () => prefs) {
    catalog = QuranAudioCatalog([firstReciter, secondReciter]);
  }
  static final firstReciter = QuranRecitation(
    id: 'everyayah:husary',
    name: 'محمود خليل الحصري',
    style: 'مرتل',
    server: 'https://example.test/first/',
    chapters: {2},
  );
  static final secondReciter = QuranRecitation(
    id: 'everyayah:maher',
    name: 'ماهر المعيقلي',
    style: 'مرتل',
    server: 'https://example.test/second/',
    chapters: {2},
  );
  QuranAudioTrack? track;
  int starts = 0;
  bool running = false;
  bool following = false;
  Completer<void>? verseLoad;
  @override
  QuranAudioTrack? get current => track;
  @override
  bool get playing => running;
  @override
  bool get buffering => loading;
  @override
  Duration get position => Duration.zero;
  @override
  bool get readingSession => following && track != null;
  @override
  void setInterfaceMessages(InterfaceMessages messages) {}
  @override
  Future<void> initialize() async {}
  @override
  Future<void> switchReciter(QuranRecitation recitation) async {
    await select(recitation);
    if (track case final current?) {
      advance('${current.surah}:${current.ayah}');
    }
  }

  @override
  Future<void> playChapter(int surah) async {
    starts++;
    running = true;
    track = selection().track(repository(), surah);
    notifyListeners();
  }

  @override
  Future<void> playReadingFrom(QuranVerse verse) async {
    starts++;
    following = true;
    running = true;
    advance(verse.key);
  }

  @override
  Future<void> playVerse(
    QuranVerse verse, {
    int? endAyah,
    int repeats = 1,
    bool followReading = false,
  }) async {
    starts++;
    following = followReading;
    loading = true;
    advance(verse.key);
    await verseLoad?.future;
    loading = false;
    running = true;
    notifyListeners();
  }

  void advance(String key) {
    final verse = repository().byKey[key]!;
    track = selection(
      verse: true,
    ).track(repository(), verse.surah, ayah: verse.ayah);
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    running = !running;
    notifyListeners();
  }
}

class FollowingController extends QuranController {
  FollowingController(
    QuranRepository repo,
    SharedPreferences prefs,
    this.testAudio,
  ) : super(
        initialRepository: repo,
        preferences: prefs,
        content: ReaderContent(),
        pageDownloads: ReaderPages(),
      );
  final FollowingMedia testAudio;
  @override
  QuranMedia get audio => testAudio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranRepository repo;
  setUpAll(() async {
    repo = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync()),
    );
    for (final family in ['QuranUI', 'Ahem', 'Roboto', 'Arial']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    }
    await (FontLoader(
      'AmiriQuran',
    )..addFont(rootBundle.load('assets/fonts/AmiriQuran.ttf'))).load();
    await (FontLoader('QuranTajweedPage2')..addFont(
          Future.value(ByteData.sublistView(await BundledMushaf().font(2))),
        ))
        .load();
    await (FontLoader('MaterialIcons')..addFont(
          Future.value(
            ByteData.sublistView(
              File(
                'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
              ).readAsBytesSync(),
            ),
          ),
        ))
        .load();
  });

  test('Quran settings have bundled text in Arabic, English and Turkish', () {
    final source = File(
      'lib/features/quran/presentation/quran_reader.dart',
    ).readAsStringSync();
    final keys = RegExp(
      r"context\.tr\(\s*'(quran\.[^']+)'",
    ).allMatches(source).map((m) => m[1]!);
    for (final language in ['ar', 'en', 'tr']) {
      final messages = InterfaceMessages.bundled(language);
      for (final key in keys) {
        expect(messages.text(key), isNot(key), reason: '$language: $key');
      }
    }
  });

  testWidgets(
    'ayah play reveals the player and toggles load, pause and resume without restarting',
    (tester) async {
      SharedPreferences.setMockInitialValues({...completedSectionGuides});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final audio = FollowingMedia(repo, prefs)..verseLoad = Completer<void>();
      final controller = FollowingController(repo, prefs, audio);
      await controller.load();
      controller.setMode(QuranReadingMode.ayah);
      final appearance = AppAppearance(prefs);
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        HaqApp(
          showStartup: false,
          appearance: appearance,
          quranController: controller,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('القرآن').last);
      await tester.pumpAndSettle();
      tester
          .state<QuranHostState>(find.byType(QuranHost))
          .openReader(repo.byKey['2:9']!);
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('quran-verse-play-2:9'));
      final player = find.byKey(const ValueKey('quran-reader-player'));
      expect(player, findsNothing);
      await tester.tap(button);
      await tester.pump();
      expect(player, findsOneWidget);
      expect(tester.widget<QCircleButton>(button).loading, isTrue);
      audio.verseLoad!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<QCircleButton>(button).icon, Icons.pause);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(audio.playing, isFalse);
      expect(tester.widget<QCircleButton>(button).icon, Icons.play_arrow);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(audio.playing, isTrue);
      expect(audio.starts, 1);
      expect(tester.widget<QCircleButton>(button).icon, Icons.pause);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      audio.dispose();
      appearance.dispose();
    },
  );

  testWidgets('surah index play starts and toggles the chapter audio', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final audio = FollowingMedia(repo, prefs)
      ..catalog = QuranAudioCatalog.fromJson(
        jsonDecode(File('assets/quran/audio_catalog.json').readAsStringSync())
            as Map<String, dynamic>,
      );
    final controller = FollowingController(repo, prefs, audio);
    await controller.load();
    final appearance = AppAppearance(prefs);
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HaqApp(
        showStartup: false,
        appearance: appearance,
        quranController: controller,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('القرآن').last);
    await tester.pumpAndSettle();
    tester.state<QuranHostState>(find.byType(QuranHost)).openIndex();
    await tester.pumpAndSettle();
    final play = find.byKey(const ValueKey('quran-play-surah-1'));
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(find.byType(QuranIndexPage), findsOneWidget);
    expect(audio.current?.surah, 1);
    expect(audio.current?.ayah, isNull);
    expect(audio.playing, isTrue);
    expect(find.byKey(const ValueKey('app-playback-dock')), findsOneWidget);
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(audio.playing, isFalse);
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(audio.playing, isTrue);
    expect(audio.starts, 1);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    audio.dispose();
    appearance.dispose();
  });

  for (final mode in QuranReadingMode.values) {
    testWidgets(
      'following audio advances ${mode.name} while player is hidden',
      (tester) async {
        SharedPreferences.setMockInitialValues({...completedSectionGuides});
        FlutterSecureStorage.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final audio = FollowingMedia(repo, prefs);
        final controller = FollowingController(repo, prefs, audio);
        await controller.load();
        controller.setMode(mode);
        final appearance = AppAppearance(prefs);
        final boundary = GlobalKey();
        tester.view.physicalSize = const Size(320, 932);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: HaqApp(
              showStartup: false,
              appearance: appearance,
              quranController: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('القرآن').last);
        await tester.pumpAndSettle();
        tester
            .state<QuranHostState>(find.byType(QuranHost))
            .openReader(repo.byKey['2:1']!);
        await tester.pumpAndSettle();
        final toolbarButton = find.byKey(
          const ValueKey('quran-reader-follow-play'),
        );
        Future<void> revealToolbar() async {
          if (toolbarButton.evaluate().isNotEmpty) return;
          if (mode == QuranReadingMode.ayah) {
            final verse = find.byKey(
              ValueKey('quran-ayah-${controller.lastKey}'),
            );
            final card = tester.getRect(verse);
            await tester.tapAt(Offset(card.center.dx, card.top + 8));
            await tester.pumpAndSettle();
            return;
          }
          final surface = tester.getRect(
            find.byKey(const ValueKey('quran-reading-surface')),
          );
          await tester.tapAt(Offset(surface.center.dx, surface.top + 8));
          await tester.pumpAndSettle();
        }

        final player = find.byKey(const ValueKey('quran-reader-player'));
        final hidePlayer = find.byKey(
          const ValueKey('quran-reader-hide-player'),
        );
        expect(toolbarButton, findsOneWidget);
        expect(find.byIcon(Icons.headphones_rounded), findsNothing);
        expect(player, findsNothing);
        expect(audio.starts, 0);
        await tester.pump(const Duration(seconds: 5));
        await revealToolbar();
        await tester.tap(toolbarButton);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('quran-reader-player')),
          findsOneWidget,
        );
        expect(
          audio.starts,
          1,
          reason: 'Opening the reader player starts the current verse',
        );
        await tester.pump(const Duration(seconds: 5));
        expect(
          find.byKey(const ValueKey('quran-reader-player')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('quran-reader-hide-player')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('quran-reader-player')), findsNothing);
        expect(audio.playing, isTrue);
        audio.advance('2:12');
        await tester.pumpAndSettle();
        if (mode == QuranReadingMode.pages) {
          final mushaf = tester.widget<QuranMushaf>(find.byType(QuranMushaf));
          expect(mushaf.playing, '2:12');
          expect(mushaf.page, repo.byKey['2:12']!.page);
          expect(
            mushaf.selected,
            isNull,
            reason: 'Playback must not become a manual selection',
          );
        } else if (mode == QuranReadingMode.ayah) {
          expect(find.byKey(const ValueKey('quran-ayah-2:12')), findsOneWidget);
        } else {
          final ink = tester.widget<InkWell>(
            find.byKey(const ValueKey('quran-select-2:12')),
          );
          expect((ink.child as Container).color, isNotNull);
          final ayah = tester.getRect(
            find.byKey(const ValueKey('quran-select-2:12')),
          );
          final surface = tester.getRect(
            find.byKey(const ValueKey('quran-reading-surface')),
          );
          expect(ayah.overlaps(surface), isTrue);
        }
        audio.advance('2:13');
        await tester.pumpAndSettle();
        expect(controller.lastKey, '2:13');
        await revealToolbar();
        await tester.tap(toolbarButton);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('quran-reader-player')),
          findsOneWidget,
        );
        expect(
          audio.starts,
          1,
          reason: 'Restoring the player must not restart audio',
        );
        expect(audio.playing, isTrue);
        await tester.tap(
          find.descendant(
            of: player,
            matching: find.text(FollowingMedia.firstReciter.name),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(FollowingMedia.secondReciter.name));
        await tester.pumpAndSettle();
        expect(player, findsOneWidget);
        expect(
          find.descendant(
            of: player,
            matching: find.text(FollowingMedia.secondReciter.name),
          ),
          findsOneWidget,
        );
        expect(audio.current?.ayah, 13);
        expect(audio.playing, isTrue);
        await tester.tap(toolbarButton);
        await tester.pumpAndSettle();
        expect(audio.playing, isFalse);
        await tester.tap(toolbarButton);
        await tester.pumpAndSettle();
        expect(audio.playing, isTrue);
        await tester.tap(hidePlayer);
        await tester.tap(find.byTooltip('تكبير السورة'));
        await tester.pumpAndSettle();
        expect(toolbarButton, findsOneWidget);
        await tester.tap(toolbarButton);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('quran-reader-player')),
          findsOneWidget,
        );
        expect(audio.starts, 1);

        final output = Platform.environment['QURAN_CAPTURE_DIR'];
        if (output != null) {
          await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            image.dispose();
            await Directory(output).create(recursive: true);
            await File(
              '$output/following-${mode.name}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
          });
        }
        await tester.tap(find.byTooltip('إغلاق التكبير'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('quran-reader-hide-player')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('quran-reader-player')), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        audio.following = false;
        audio.running = false;
        await revealToolbar();
        await tester.tap(toolbarButton);
        await tester.pumpAndSettle();
        expect(
          audio.starts,
          2,
          reason: 'Top play starts a reading queue after single-ayah playback',
        );
        expect(audio.readingSession, isTrue);
        expect(
          find.byKey(const ValueKey('quran-reader-player')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = const Size(932, 430);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'The reader and visible player must fit landscape',
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        controller.dispose();
        audio.dispose();
        appearance.dispose();
      },
    );
  }
}
