import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_experience.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/navigation/app_bottom_navigation.dart';
import 'package:haq_app/settings_pages.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/features/quran/data/quran_audio.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/data/quran_downloads.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_audio_widgets.dart';

import 'quran_playback_ownership_test.dart' show OwnershipPlayer;

class NavigationTestMedia extends QuranMedia {
  NavigationTestMedia()
    : super(
        repository: () => QuranRepository.fromJson(
          jsonDecode(File('assets/quran/quran.json').readAsStringSync())
              as Map<String, dynamic>,
        ),
        preferences: () => throw UnimplementedError(),
      );
  bool started = false, paused = false;
  int serial = 0, stops = 0;
  Duration elapsed = Duration.zero;
  @override
  QuranAudioTrack? get current => started
      ? QuranAudioTrack(
          id: 'test-$serial',
          recitation: 'test',
          reciter: 'قارئ الاختبار',
          title: 'المقطع الجاري',
          surah: 1,
          url: 'https://example.com/test.mp3',
          version: '1',
          quality: 'test',
        )
      : null;
  @override
  bool get playing => started && !paused;
  @override
  bool get buffering => false;
  @override
  int get playbackSession => serial;
  @override
  Duration get position => elapsed;
  @override
  Duration? get duration => const Duration(seconds: 100);
  void begin() {
    started = true;
    paused = false;
    serial++;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    stops++;
    started = false;
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    paused = !paused;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration value) async {
    elapsed = value;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Tajawal',
    )..addFont(rootBundle.load('assets/fonts/Tajawal-Regular.ttf'))).load();
    await (FontLoader(
      'QuranUI',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    await (FontLoader(
      'AmiriQuran',
    )..addFont(rootBundle.load('assets/fonts/AmiriQuran.ttf'))).load();
    final icons = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
  });
  late AppExperienceController controller;
  late NavigationTestMedia audio;
  late AppAppearance appearance;
  late NavigatorObserver rootObserver, nestedObserver;
  final nested = GlobalKey<NavigatorState>();
  final previewKey = GlobalKey();
  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('RELIGIOUS_PREVIEWS')) return;
    final previousShadows = debugDisableShadows;
    debugDisableShadows = false;
    try {
      void repaint(RenderObject object) {
        object.markNeedsPaint();
        object.visitChildren(repaint);
      }

      repaint(previewKey.currentContext!.findRenderObject()!);
      await tester.pump();
      await tester.runAsync(() async {
        final boundary =
            previewKey.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('build/experience-preview').create(recursive: true);
        await File(
          'build/experience-preview/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    } finally {
      debugDisableShadows = previousShadows;
    }
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearance = AppAppearance(await SharedPreferences.getInstance());
    controller = AppExperienceController();
    audio = NavigationTestMedia();
    rootObserver = controller.observer('root');
    nestedObserver = controller.observer('quran');
    controller.register(audio);
    controller.surface = 'quran';
  });
  tearDown(() {
    controller.dispose();
    audio.dispose();
    appearance.dispose();
  });

  Future<void> pump(
    WidgetTester tester, {
    double width = 426,
    double scale = 1,
    bool withPlayer = false,
    AppLocalization? localization,
  }) async {
    tester.view.physicalSize = Size(width, 922);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = MaterialApp(
      theme: ThemeData(
        fontFamily: 'Tajawal',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF075158)),
      ),
      navigatorKey: controller.navigatorKey,
      navigatorObservers: [rootObserver],
      builder: (context, child) => AppearanceScope(
        controller: appearance,
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(
            key: previewKey,
            child: AppExperienceOverlay(controller: controller, child: child!),
          ),
        ),
      ),
      home: Scaffold(
        body: Navigator(
          key: nested,
          observers: [nestedObserver],
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (context) => SingleChildScrollView(
              child: Column(
                children: [
                  TextButton(
                    child: const Text('الانتقال'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const Scaffold(
                          body: Center(child: Text('صفحة ثانية')),
                        ),
                      ),
                    ),
                  ),
                  if (withPlayer)
                    QuranPlayerPanel(
                      media: audio,
                      repository: audio.repository(),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      localization == null
          ? app
          : LocalizationScope(controller: localization, child: app),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'settings bars stay above the player and remain tappable on nested routes',
    (tester) async {
      await pump(tester);
      audio.begin();
      controller.minimize(audio);
      await tester.pumpAndSettle();
      final root = controller.navigatorKey.currentState!;
      root.push<void>(
        MaterialPageRoute<void>(
          settings: const BottomNavigationRouteSettings(
            name: '/services/settings',
          ),
          builder: (_) => SettingsPage(
            onDestinationSelected: (_) =>
                root.popUntil((route) => route.isFirst),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final detail in [false, true]) {
        if (detail) {
          await tester.tap(find.text('المظهر وإعدادات العرض'));
          await tester.pumpAndSettle();
        }
        expect(controller.hasBottomBar, isTrue);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(
          tester.getRect(find.byType(AppPlaybackDock)).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
        );
      }
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('الرئيسية'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage, skipOffstage: false), findsNothing);
      expect(
        find.byType(SettingsDetailPage, skipOffstage: false),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('nested routes and root settings open without a loading banner', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('الانتقال'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('app-navigation-loader')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('صفحة ثانية'), findsOneWidget);
    nested.currentState!.pop();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('app-navigation-loader')), findsNothing);
    await tester.pumpAndSettle();
    controller.navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('الإعدادات')),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('app-navigation-loader')), findsNothing);
    await tester.pumpAndSettle();
    expect(controller.hasBottomBar, isFalse);
  });

  testWidgets('minimize and leaving share one player and preserve playback', (
    tester,
  ) async {
    await pump(tester, width: 320, scale: 1.3, withPlayer: true);
    audio.begin();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تصغير المشغل'));
    await tester.pumpAndSettle();
    final dock = find.byKey(const ValueKey('app-playback-dock'));
    expect(dock, findsOneWidget);
    final before = tester.widget<QuranPlayerPanel>(
      find.descendant(of: dock, matching: find.byType(QuranPlayerPanel)),
    );
    expect(before.media, same(audio));
    expect(before.compact, isTrue);
    await audio.seek(const Duration(seconds: 37));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: dock, matching: find.text('المقطع الجاري')),
    );
    await tester.pumpAndSettle();
    expect(dock, findsNothing);
    expect(find.byTooltip('تصغير المشغل'), findsOneWidget);
    await capture(tester, 'audio-full-sheet');
    await tester.tap(find.byTooltip('تصغير المشغل').last);
    await tester.pumpAndSettle();
    expect(dock, findsOneWidget);
    expect(audio.elapsed.inSeconds, 37);
    expect(audio.serial, 1);
    await tester.tap(find.text('الانتقال'));
    await tester.pumpAndSettle();
    expect(find.text('متابعة الاستماع؟'), findsNothing);
    expect(dock, findsOneWidget);
    expect(audio.elapsed.inSeconds, 37);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'image sharing keeps playback and leaves the editor free of the floating dock',
    (tester) async {
      await pump(tester, withPlayer: true);
      audio.begin();
      await tester.pumpAndSettle();
      await audio.seek(const Duration(seconds: 37));
      void openShare() => controller.navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/share/card'),
          builder: (_) =>
              const Scaffold(body: Center(child: Text('مصمم المشاركة'))),
        ),
      );
      openShare();
      await tester.pumpAndSettle();
      expect(find.text('مصمم المشاركة'), findsOneWidget);
      expect(find.text('متابعة الاستماع؟'), findsNothing);
      expect(find.byKey(const ValueKey('app-playback-dock')), findsNothing);
      expect(audio.playing, isTrue);
      controller.navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('تصغير المشغل'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-playback-dock')), findsOneWidget);
      openShare();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-playback-dock')), findsNothing);
      expect(audio.elapsed.inSeconds, 37);
      expect(audio.playing, isTrue);
      controller.navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-playback-dock')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('minimizing on the original page survives navigation and pause', (
    tester,
  ) async {
    await pump(tester);
    audio.begin();
    await tester.pumpAndSettle();
    controller.minimize(audio);
    await tester.pumpAndSettle();
    expect(find.byType(AppPlaybackDock), findsOneWidget);
    await audio.toggle();
    await tester.tap(find.text('الانتقال'));
    await tester.pumpAndSettle();
    expect(find.text('متابعة الاستماع؟'), findsNothing);
    expect(find.byType(AppPlaybackDock), findsOneWidget);
    expect(audio.playing, isFalse);
    nested.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(AppPlaybackDock), findsOneWidget);
  });

  testWidgets(
    'English continuation dialog and dock keep personal Arabic recording metadata',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(tester, width: 320, scale: 1.3, localization: localization);
      audio.begin();
      await tester.pumpAndSettle();
      await tester.tap(find.text('الانتقال'));
      await tester.pumpAndSettle();
      expect(find.text('Continue listening?'), findsOneWidget);
      await tester.tap(find.text('Yes, continue listening'));
      await tester.pumpAndSettle();
      expect(audio.playing, isTrue);
      expect(audio.stops, 0);
      expect(find.text('المقطع الجاري'), findsOneWidget);
      expect(find.byTooltip('Close player and stop audio'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close player and stop audio'));
      await tester.pumpAndSettle();
      expect(audio.playing, isFalse);
      expect(audio.stops, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'leaving audio page asks once and No stops and removes playback',
    (tester) async {
      await pump(tester);
      audio.begin();
      await tester.pumpAndSettle();
      await tester.tap(find.text('الانتقال'));
      await tester.pumpAndSettle();
      expect(find.text('متابعة الاستماع؟'), findsOneWidget);
      await tester.tap(find.text('لا، إيقاف الصوت'));
      await tester.pumpAndSettle();
      expect(audio.stops, 1);
      expect(audio.playing, isFalse);
      expect(find.byKey(const ValueKey('app-playback-dock')), findsNothing);
    },
  );

  testWidgets(
    'Yes keeps one RTL dock across destinations, collapse, seek and stop',
    (tester) async {
      await pump(tester, width: 320, scale: 1.3);
      audio.begin();
      await tester.pumpAndSettle();
      await tester.tap(find.text('الانتقال'));
      await tester.pumpAndSettle();
      await capture(tester, 'audio-leave-confirmation');
      await tester.tap(find.text('نعم، متابعة الاستماع'));
      await tester.pumpAndSettle();
      expect(audio.playing, isTrue);
      await capture(tester, 'audio-expanded-rtl');
      expect(find.byKey(const ValueKey('app-playback-dock')), findsOneWidget);
      final slider = find.byKey(const ValueKey('app-playback-seek'));
      expect(Directionality.of(tester.element(slider)), TextDirection.rtl);
      final bounds = tester.getRect(slider);
      await tester.tapAt(Offset(bounds.left + 20, bounds.center.dy));
      await tester.pumpAndSettle();
      expect(audio.position.inSeconds, greaterThan(50));
      await tester.tap(find.byTooltip('طي المشغل'));
      await tester.pumpAndSettle();
      await capture(tester, 'audio-collapsed');
      expect(slider, findsNothing);
      expect(find.byKey(const ValueKey('quran-player-bubble')), findsOneWidget);
      expect(audio.playing, isTrue);
      await tester.tap(find.byTooltip('إظهار مشغل القرآن'));
      await tester.pumpAndSettle();
      expect(slider, findsOneWidget);
      final dock = tester.getRect(
        find.byKey(const ValueKey('app-playback-dock')),
      );
      await tester.dragFrom(
        Offset(dock.right - 45, dock.top + 12),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      expect(controller.dockOnLeft, isTrue);
      expect(audio.playing, isTrue);
      expect(find.byKey(const ValueKey('quran-player-bubble')), findsOneWidget);
      await tester.tap(find.byTooltip('إظهار مشغل القرآن'));
      await tester.pumpAndSettle();
      controller.changeSurface('more');
      await tester.pumpAndSettle();
      expect(find.text('متابعة الاستماع؟'), findsNothing);
      expect(find.byKey(const ValueKey('app-playback-dock')), findsOneWidget);
      await tester.tap(find.byTooltip('إغلاق المشغل وإيقاف الصوت'));
      await tester.pumpAndSettle();
      expect(audio.stops, 1);
      expect(find.byKey(const ValueKey('app-playback-dock')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('playback controls work after leaving the Mushaf', (
    tester,
  ) async {
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final repo = audio.repository();
    final player = OwnershipPlayer();
    final handler = QuranAudioHandler(player: player);
    final folder = Directory.systemTemp.createTempSync('haq_mushaf_dock_');
    final prefs = await SharedPreferences.getInstance();
    final media =
        QuranMedia(
            repository: () => repo,
            preferences: () => prefs,
            handlerFactory: () async => handler,
            downloads: QuranDownloads(directory: folder),
          )
          ..catalog = QuranAudioCatalog.fromJson(
            jsonDecode(
                  File('assets/quran/audio_catalog.json').readAsStringSync(),
                )
                as Map<String, dynamic>,
          );
    // An injected handler bypasses the production playback-state subscription.
    final playback = handler.playbackState.listen((_) {
      media.refreshPublishedSources();
    });
    controller.register(media);
    addTearDown(() {
      unawaited(playback.cancel());
      controller.unregister(media);
      media.dispose();
      unawaited(player.dispose());
      folder.deleteSync(recursive: true);
    });

    await pump(tester, width: 320, scale: 1.3);
    nested.currentState!.push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/quran/read/112:1'),
        builder: (_) => const Scaffold(body: Text('المصحف')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => media.playReadingFrom(repo.byKey['112:1']!));
    await tester.pumpAndSettle();
    expect(media.playing, isTrue);
    expect(media.playingTracks, hasLength(4));
    final session = media.playbackSession;

    nested.currentState!.pop();
    await tester.pumpAndSettle();
    await tap(find.text('نعم، متابعة الاستماع'));

    final dock = find.byKey(const ValueKey('app-playback-dock'));
    expect(dock, findsOneWidget);
    expect(
      tester
          .widget<QuranPlayerPanel>(
            find.descendant(of: dock, matching: find.byType(QuranPlayerPanel)),
          )
          .media,
      same(media),
    );
    expect(media.current?.ayah, 1);

    await tap(find.text('1x'));
    await tap(find.text('1.5x'));
    expect(player.rate, 1.5);

    await tap(find.byTooltip('التكرار'));
    await tap(find.text('تكرار التلاوة الحالية'));
    expect(player.loopMode, LoopMode.one);
    await tap(find.byTooltip('التكرار'));
    await tap(find.text('تكرار القائمة أو نطاق الآيات'));
    expect(player.loopMode, LoopMode.all);
    await tap(find.byTooltip('التكرار'));
    await tap(find.text('دون تكرار'));
    expect(player.loopMode, LoopMode.off);

    final timer = find.byKey(const ValueKey('quran-sleep-timer'));
    final applyTimer = find.byKey(const ValueKey('quran-timer-apply'));
    await tap(timer);
    await tap(find.byKey(const ValueKey('quran-timer-minutes-5')));
    await tap(applyTimer);
    expect(media.stopAt, isNotNull);
    await tap(timer);
    await tap(find.byKey(const ValueKey('quran-timer-cancel')));
    expect(media.sleepTimerActive, isFalse);

    await tap(find.descendant(of: dock, matching: find.byIcon(Icons.pause)));
    expect(media.playing, isFalse);
    await tap(
      find.descendant(of: dock, matching: find.byIcon(Icons.play_arrow)),
    );
    expect(media.playing, isTrue);
    await tap(find.byTooltip('التلاوة التالية'));
    expect(media.current?.ayah, 2);
    await tap(find.byTooltip('التلاوة السابقة'));
    expect(media.current?.ayah, 1);

    await tap(find.byTooltip('قائمة التشغيل وخيارات التلاوة'));
    await tap(find.text('قائمة التشغيل'));
    expect(find.byType(ListTile), findsNWidgets(4));
    await tap(find.byType(ListTile).at(2));
    expect(media.current?.ayah, 3);

    player.emit(index: 2, duration: const Duration(seconds: 60));
    await tester.pumpAndSettle();
    final seek = find.byKey(const ValueKey('app-playback-seek'));
    await tap(seek);
    expect(player.position, greaterThan(Duration.zero));
    final position = player.position;
    final trackTitle = media.current!.localizedTitle(
      tester.element(dock),
      repo,
    );
    await tap(find.descendant(of: dock, matching: find.text(trackTitle)));
    expect(dock, findsNothing);
    await tap(find.byTooltip('تقديم 10 ثوانٍ'));
    expect(player.position, position + const Duration(seconds: 10));
    await tap(find.byTooltip('إرجاع 10 ثوانٍ'));
    expect(player.position, position);
    await tap(find.byTooltip('تصغير المشغل'));
    expect(dock, findsOneWidget);
    expect(media.playbackSession, session);
    await tap(find.byTooltip('طي المشغل'));
    await tap(find.byTooltip('إظهار مشغل القرآن'));

    await tap(find.byTooltip('قائمة التشغيل وخيارات التلاوة'));
    await tap(find.text('فتح المشغل'));
    expect(dock, findsNothing);
    await tap(find.byTooltip('تصغير المشغل'));
    expect(dock, findsOneWidget);

    await tap(timer);
    await tap(find.byKey(const ValueKey('quran-timer-minutes-5')));
    await tap(applyTimer);
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(media.sleepTimerActive, isFalse);
    expect(media.playing, isFalse);
    expect(media.playbackSession, session);
    await tap(
      find.descendant(of: dock, matching: find.byIcon(Icons.play_arrow)),
    );
    expect(media.playing, isTrue);

    await tap(find.byTooltip('قائمة التشغيل وخيارات التلاوة'));
    await tap(find.text('إيقاف التلاوة'));
    expect(media.playing, isFalse);
    expect(dock, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'returning to original page hides dock and asks on next departure',
    (tester) async {
      await pump(tester);
      audio.begin();
      await tester.pumpAndSettle();
      await tester.tap(find.text('الانتقال'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('نعم، متابعة الاستماع'));
      await tester.pumpAndSettle();
      nested.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-playback-dock')), findsNothing);
      await tester.tap(find.text('الانتقال'));
      await tester.pumpAndSettle();
      expect(find.text('متابعة الاستماع؟'), findsOneWidget);
      await tester.tap(find.text('لا، إيقاف الصوت'));
      await tester.pumpAndSettle();
      expect(audio.playing, isFalse);
    },
  );

  testWidgets('popup menus do not count as leaving; new audio asks again', (
    tester,
  ) async {
    await pump(tester);
    audio.begin();
    await tester.pumpAndSettle();
    showDialog<void>(
      context: controller.navigatorKey.currentContext!,
      builder: (context) => AlertDialog(
        title: const Text('قائمة'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('متابعة الاستماع؟'), findsNothing);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الانتقال'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نعم، متابعة الاستماع'));
    await tester.pumpAndSettle();
    audio.begin();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-playback-dock')), findsNothing);
    nested.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('متابعة الاستماع؟'), findsOneWidget);
    await tester.tap(find.text('لا، إيقاف الصوت'));
    await tester.pumpAndSettle();
  });
}
