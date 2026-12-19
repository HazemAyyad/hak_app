import 'support/completed_section_guides.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/branding/haq_logo.dart';
import 'package:haq_app/main.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_host.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/navigation/app_bottom_navigation.dart';
import 'package:haq_app/navigation/app_section.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/visual_audit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranRepository repository;
  late AppAppearance appearance;
  late QuranController quran;
  late ReligiousController religious;
  setUpAll(() async {
    await loadVisualAuditFonts();
    repository = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    for (final font in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('Tajawal', 'assets/fonts/Tajawal-Regular.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    final flutterRoot =
        Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
    final icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    final preferences = await SharedPreferences.getInstance();
    appearance = AppAppearance(preferences);
    quran = QuranController(
      initialRepository: repository,
      preferences: preferences,
    );
    await quran.load();
    religious = ReligiousController(
      quran: quran,
      initialCatalog: ReligiousCatalog.fromJson(
        jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );
    await religious.load();
  });
  tearDown(() {
    appearance.dispose();
    religious.dispose();
    quran.dispose();
  });

  testWidgets('home account button follows the signed-in profile photo', (
    tester,
  ) async {
    const url = 'https://example.com/profile.jpg';
    const provider = NetworkImage(url);
    final image = (await tester.runAsync(() => createTestImage(cache: false)))!;
    imageCache.putIfAbsent(
      provider,
      () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image))),
    );
    final account = quran.account;
    account.profile = {'id': 1, 'name': 'اسم المستخدم', 'photo_url': url};
    void notifyAccountChanged() {
      // Simulate the notification sent after an account update is saved.
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      account.notifyListeners();
    }

    await tester.pumpWidget(
      HaqApp(
        showStartup: false,
        appearance: appearance,
        quranController: quran,
        religiousController: religious,
      ),
    );
    await tester.pumpAndSettle();

    final accountButton = find.byTooltip('الحساب');
    final photo = find.descendant(
      of: accountButton,
      matching: find.byWidgetPredicate(
        (widget) => widget is Image && widget.image == provider,
      ),
    );
    expect(photo, findsOneWidget);
    final renderedPhoto = find.descendant(
      of: photo,
      matching: find.byType(RawImage),
    );
    expect(tester.widget<RawImage>(renderedPhoto).image, isNotNull);

    account.profile!['photo_url'] = null;
    notifyAccountChanged();
    await tester.pumpAndSettle();

    expect(photo, findsNothing);
    expect(
      find.descendant(
        of: accountButton,
        matching: find.byIcon(Icons.person_outline),
      ),
      findsOneWidget,
    );
    account.profile = null;
    notifyAccountChanged();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'returning to the retained Mushaf keeps the bottom bar outside its page',
    (tester) async {
      await tester.pumpWidget(
        HaqApp(
          showStartup: false,
          appearance: appearance,
          quranController: quran,
          religiousController: religious,
        ),
      );
      await tester.pumpAndSettle();
      final homeNavigation = tester.widget<AppBottomNavigation>(
        find.byType(AppBottomNavigation),
      );
      homeNavigation.onSelected(AppSection.quran.index);
      await tester.pumpAndSettle();
      tester
          .widget<QuranHost>(find.byType(QuranHost))
          .onFullscreenChanged(true);
      await tester.pump();
      expect(find.byType(AppBottomNavigation), findsNothing);

      // Simulate a home/widget destination while the indexed reader is retained.
      homeNavigation.onSelected(AppSection.home.index);
      await tester.pumpAndSettle();
      expect(find.byType(AppBottomNavigation), findsOneWidget);
      tester
          .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
          .onSelected(AppSection.quran.index);
      await tester.pumpAndSettle();
      expect(find.byType(AppBottomNavigation), findsNothing);
      tester
          .widget<QuranHost>(find.byType(QuranHost))
          .onFullscreenChanged(false);
      await tester.pump();
      expect(find.byType(AppBottomNavigation), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Friday card keeps content and action visible at reduced text scale',
    (tester) async {
      var taps = 0;
      for (final font in [AppFont.cairo, AppFont.tajawal]) {
        await appearance.setFont(font);
        await tester.pumpWidget(
          AppearanceScope(
            controller: appearance,
            child: MaterialApp(
              theme: ThemeData(fontFamily: font.family),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(392.7, 800),
                  textScaler: TextScaler.linear(.85),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Scaffold(
                    body: Center(
                      child: SizedBox(
                        width: 360.7,
                        child: FridayCard(onTap: () => taps++),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: font.id);
        await tester.tap(find.text('عرض المحتوى'));
      }
      expect(taps, 2);
    },
  );

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('home reference preview ${mode.name}', (tester) async {
      tester.view.physicalSize = const Size(412, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await appearance.setMode(mode);
      // A real saved reading fixture; the app still starts empty for new users.
      quran.remember(repository.byKey['2:255']!);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: HaqApp(
            showStartup: false,
            appearance: appearance,
            quranController: quran,
            religiousController: religious,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      final logo = haqLogoAsset(darkBackground: mode == ThemeMode.dark);
      await tester.runAsync(() async {
        for (final asset in [
          'assets/home/header_light.webp',
          'assets/home/header_dark.webp',
          'assets/home/reading.webp',
          'assets/home/dawn.webp',
          'assets/home/lantern.webp',
          logo,
        ]) {
          await precacheImage(
            AssetImage(asset),
            key.currentContext!,
          ).timeout(const Duration(seconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && widget.image == AssetImage(logo),
        ),
        findsOneWidget,
      );
      expect(find.text('الآية 255'), findsOneWidget);
      expect(find.text('محتوى اليوم'), findsOneWidget);
      expect(find.text('سورة الطلاق - الآية 4'), findsOneWidget);
      final content = tester
          .widgetList<ListenableBuilder>(find.byType(ListenableBuilder))
          .map((builder) => builder.listenable)
          .whereType<ReligiousController>()
          .first;
      expect(
        content.articles.length,
        greaterThanOrEqualTo(2),
        reason:
            'loading=${content.loading}; error=${content.error}; catalog=${content.catalog != null}',
      );
      expect(find.text('مقالة'), findsNWidgets(2));
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary
            .toImage(pixelRatio: 1.5)
            .timeout(const Duration(seconds: 10));
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final directory = Directory(visualPath('build/home-preview'));
        await directory.create(recursive: true);
        await File(
          '${directory.path}/${mode.name}.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    });

    for (final font in [AppFont.cairo, AppFont.tajawal]) {
      testWidgets('home narrow enlarged text ${mode.name} ${font.id}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await appearance.setMode(mode);
        await appearance.setFont(font);
        await appearance.setFontScale(1.2);
        await tester.pumpWidget(
          HaqApp(
            showStartup: false,
            appearance: appearance,
            quranController: quran,
            religiousController: religious,
          ),
        );
        await tester.pumpAndSettle();
        final scroll = find.byType(CustomScrollView).first;
        for (var i = 0; i < 6; i++) {
          expect(tester.takeException(), isNull);
          await tester.drag(scroll, const Offset(0, -350));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
