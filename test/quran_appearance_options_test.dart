import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_font_appearance.dart';
import 'package:haq_app/features/quran/presentation/quran_reader.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf_line.dart';
import 'package:haq_app/features/quran/presentation/quran_ornaments.dart';
import 'package:haq_app/features/quran/presentation/quran_script.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'quran_media_test.dart' show StubHttp;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranRepository repo;
  late QuranController c;
  late AppAppearance appearance;
  final boundary = GlobalKey();
  setUpAll(() async {
    repo = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    for (final (family, file) in [
      ('QuranUI', 'Cairo.ttf'),
      ...QuranScriptFont.values.map((f) => (f.family, '${f.family}.ttf')),
    ]) {
      await (FontLoader(family)..addFont(
            Future.value(
              ByteData.sublistView(
                File('assets/fonts/$file').readAsBytesSync(),
              ),
            ),
          ))
          .load();
    }
    final icons = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
    final content = QuranContent();
    for (final appearance in QuranPageFont.values) {
      await content.pageFont(2, appearance: appearance);
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    c = QuranController(initialRepository: repo, preferences: prefs);
    await c.load();
    appearance = AppAppearance(prefs);
  });
  tearDown(() {
    c.dispose();
    appearance.dispose();
  });

  testWidgets(
    'ayah digits stay optically centered for one, two and three digit numbers',
    (tester) async {
      tester.view.physicalSize = const Size(800, 240);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final number in ['١', '٣٣', '٢٨٦', '1', '33', '286']) {
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: RepaintBoundary(
                  key: key,
                  child: ColoredBox(
                    color: Colors.white,
                    child: QuranAyahOrnament(
                      number: number,
                      size: 96,
                      color: Colors.red,
                      ink: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final render =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 2);
          final rgba = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          var left = image.width, top = image.height, right = 0, bottom = 0;
          for (var y = 0; y < image.height; y++) {
            for (var x = 0; x < image.width; x++) {
              final offset = (y * image.width + x) * 4;
              if (rgba.getUint8(offset) < 64 &&
                  rgba.getUint8(offset + 1) < 64 &&
                  rgba.getUint8(offset + 2) < 64) {
                if (x < left) left = x;
                if (x > right) right = x;
                if (y < top) top = y;
                if (y > bottom) bottom = y;
              }
            }
          }
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final file = File('build/haq-request-previews/number-$number.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png.buffer.asUint8List());
          expect(right, greaterThan(left));
          expect(
            ((left + right + 1) / 2 - image.width / 2).abs(),
            lessThanOrEqualTo(5),
            reason: '$number horizontal ink bounds',
          );
          expect(
            ((top + bottom + 1) / 2 - image.height / 2).abs(),
            lessThanOrEqualTo(6),
            reason: '$number vertical ink bounds',
          );
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final appearance in [QuranPageFont.original, QuranPageFont.monochrome]) {
    testWidgets(
      'page ink expansion thickens $appearance Mushaf glyphs without altering their text',
      (tester) async {
        final page = (await tester.runAsync(
          () => QuranContent().page(2, repo),
        ))!;
        final glyphs = page.words.take(4).map((word) => word.glyph).join(' ');
        final counts = <int>[];
        for (final weight in [FontWeight.w400, FontWeight.w600]) {
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: RepaintBoundary(
                  key: key,
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox(
                      width: 600,
                      height: 180,
                      child: Center(
                        child: Text(
                          glyphs,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontFamily: MushafPageData.fontFor(2, appearance),
                            fontSize: 58,
                            fontWeight: weight,
                            color: Colors.black,
                            shadows: weight == FontWeight.w600
                                ? quranPageInkShadows(
                                    MushafPageData.fontFor(2, appearance),
                                    Colors.black,
                                    58,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            final render =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 2);
            final rgba = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            var ink = 0;
            for (var i = 0; i < rgba.lengthInBytes; i += 4) {
              if (rgba.getUint8(i) < 245 ||
                  rgba.getUint8(i + 1) < 245 ||
                  rgba.getUint8(i + 2) < 245) {
                ink++;
              }
            }
            counts.add(ink);
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            final file = File(
              'build/haq-request-previews/mushaf-${appearance.name}-weight-${weight.value}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(png.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(counts.last, greaterThan(counts.first * 1.01));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    'page font persists independently and legacy or unknown choices retain the original font',
    () async {
      c.setPageFont(QuranScriptFont.lateef);
      await c.flushReading();
      final saved =
          jsonDecode(c.preferences!.getString('quran.state.v1')!)
              as Map<String, dynamic>;
      expect(saved['pageFont'], 'lateef');
      c.restoreState(saved);
      expect(c.pageFont, QuranScriptFont.lateef);
      expect(c.scriptFont, QuranScriptFont.amiri);
      expect(c.showTajweed, false);
      c.restoreState({'pageFont': 'unknown'});
      expect(c.pageFont, isNull);
      c.restoreState({});
      expect(c.pageFont, isNull);
    },
  );

  testWidgets(
    'page settings select five bundled faces and retain the disabled Tajweed preference',
    (tester) async {
      c.setMode(QuranReadingMode.pages);
      await tester.pumpWidget(
        AppearanceScope(
          controller: appearance,
          child: MaterialApp(
            home: Scaffold(body: QuranReadingSettings(controller: c)),
          ),
        ),
      );
      for (final font in QuranScriptFont.values) {
        final dropdown = find.byType(DropdownButtonFormField<String>);
        await tester.ensureVisible(dropdown);
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text(font.label).last);
        await tester.pumpAndSettle();
        expect(c.pageFont, font);
        expect(
          c.showTajweed,
          false,
          reason: 'Changing a face must retain the saved Tajweed preference',
        );
        expect(
          tester
              .widget<Text>(find.text(repo.verses.first.text))
              .style!
              .fontFamily,
          font.family,
        );
      }
      await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خط المصحف الأصلي').last);
      await tester.pumpAndSettle();
      expect(c.pageFont, isNull);
      expect(c.showTajweed, false);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'legacy preferences default to monochrome and unknown fields do not select an invalid font',
    () {
      c.restoreState({'mode': 'continuous', 'fontSize': 24, 'paper': 'light'});
      expect(c.scriptFont, QuranScriptFont.amiri);
      expect(c.showTajweed, false);
      c.restoreState({'tajweed': true});
      expect(c.showTajweed, true);
      c.restoreState({'font': 'unknown', 'tajweed': 'false'});
      expect(c.scriptFont, QuranScriptFont.amiri);
      expect(c.showTajweed, false);
    },
  );

  test(
    'email registration uses the verified public API prefix and needs no Google configuration',
    () async {
      final paths = <String>[];
      c.account.dio.httpClientAdapter = StubHttp((request) {
        paths.add(request.uri.path);
        Map<String, dynamic> data;
        if (request.uri.path.endsWith('/register')) {
          expect(request.uri.path, '/public/api/v1/religious/account/register');
          expect((request.data as Map)['name'], 'قارئ');
          data = {
            'account': {
              'id': 1,
              'name': 'قارئ',
              'email': 'reader@example.test',
            },
            'token': 'test-token',
          };
        } else {
          expect(request.uri.path, '/public/api/v1/quran/sync');
          data = {
            'revision': 0,
            'acknowledged': [],
            'conflicts': [],
            'entities': {},
          };
        }
        return ResponseBody.fromString(
          jsonEncode({'data': data}),
          request.uri.path.endsWith('/register') ? 201 : 200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });
      await c.account.authenticate(
        register: true,
        email: 'reader@example.test',
        password: 'test-password-long',
        name: 'قارئ',
        mergeGuest: false,
      );
      expect(c.account.error, isNull);
      expect(c.account.profile?['id'], 1);
      expect(paths.any((p) => p.endsWith('/google')), false);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'five usable font choices, live preview and Tajweed toggle fit the settings ${dark ? 'dark' : 'light'}',
      (tester) async {
        c.setMode(QuranReadingMode.continuous);
        tester.view.physicalSize = const Size(390, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          AppearanceScope(
            controller: appearance,
            child: RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ThemeData(
                  fontFamily: 'QuranUI',
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
                home: Scaffold(
                  body: Directionality(
                    textDirection: TextDirection.rtl,
                    child: QuranReadingSettings(controller: c),
                  ),
                ),
              ),
            ),
          ),
        );
        for (final font in QuranScriptFont.values) {
          final dropdown = find.byType(
            DropdownButtonFormField<QuranScriptFont>,
          );
          await tester.ensureVisible(dropdown);
          await tester.tap(dropdown);
          await tester.pumpAndSettle();
          await tester.tap(find.text(font.label).last);
          await tester.pumpAndSettle();
          expect(c.scriptFont, font);
          final sample = find.text(repo.verses.first.text);
          expect(tester.widget<Text>(sample).style?.fontFamily, font.family);
        }
        final toggle = find.byKey(const ValueKey('quran-show-tajweed'));
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(c.showTajweed, true);
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final dir = Directory('build/quran-appearance-preview')
            ..createSync(recursive: true);
          File(
            '${dir.path}/settings-${dark ? 'dark' : 'light'}-default.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('monochrome glyphs preserve verse taps and selection geometry', (
    tester,
  ) async {
    final verse = repo.byKey['2:2']!;
    final words = [
      MushafWord(
        key: verse.key,
        position: 1,
        line: 1,
        glyph: verse.text,
        text: verse.text,
      ),
    ];
    String? selected;
    for (final ink in [Colors.black, Colors.white]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 80,
              child: QuranMushafLine(
                words: words,
                fontFamily: 'AmiriQuran',
                fontSize: 25,
                centered: true,
                selected: '',
                repository: repo,
                ink: ink,
                onSelect: (v) => selected = v.key,
                onOptions: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('mushaf-word-${verse.key}-1')));
      await tester.pump();
      expect(selected, verse.key);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'real QCF V4 palette disappears while glyphs remain when Tajweed is disabled',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final page = MushafPageData.parse(
        2,
        jsonDecode(File('test/fixtures/quran/page2.json').readAsStringSync())
            as Map<String, dynamic>,
        repo,
      );
      final groups = <int, List<MushafWord>>{};
      for (final w in page.words) {
        groups.putIfAbsent(w.line, () => []).add(w);
      }
      final counts = <int>[];
      for (final appearance in QuranPageFont.values) {
        final dark = appearance == QuranPageFont.dark;
        await tester.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: boundary,
              child: ColoredBox(
                color: dark ? const Color(0xFF172833) : Colors.white,
                child: Column(
                  children: [
                    for (final line in groups.values)
                      SizedBox(
                        width: 560,
                        height: 60,
                        child: QuranMushafLine(
                          words: line,
                          fontFamily: MushafPageData.fontFor(2, appearance),
                          fontSize: 36,
                          centered: true,
                          selected: '',
                          repository: repo,
                          onSelect: (_) {},
                          onOptions: (_) {},
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          var count = 0, nearWhite = 0;
          final bytes = data!.buffer.asUint8List();
          for (var i = 0; i < bytes.length; i += 4) {
            final channels = [bytes[i], bytes[i + 1], bytes[i + 2]]..sort();
            if (channels.last - channels.first > 25) count++;
            if (channels.first > 235) nearWhite++;
          }
          counts.add(count);
          if (dark) expect(nearWhite, greaterThan(400));
          final dir = Directory('build/quran-appearance-preview')
            ..createSync(recursive: true);
          File(
            '${dir.path}/tajweed-${appearance.name}.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        });
        expect(tester.takeException(), isNull);
      }
      expect(counts.first, greaterThan(100));
      expect(counts.last, 0);
    },
  );
  testWidgets(
    'page 44 removes frames around marks while retaining the pause glyphs',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final content = QuranContent();
      final page = (await tester.runAsync(() async {
        final source = await content.mushaf.font(44);
        final standaloneSource = await content.mushaf.font(42);
        // These are the supplemental outlines on the words marked in
        // the page 44 report, including the ring on يَشَآءُۚ.
        const guides = {98: 101, 156: 159, 173: 177, 283: 286, 383: 387};
        final layers = _colorGlyphLayers(source);
        final standalone = _colorGlyphLayers(standaloneSource);
        for (final mode in [QuranPageFont.original, QuranPageFont.dark]) {
          final display = _colorGlyphLayers(quranFontAppearance(source, mode));
          for (final MapEntry(key: word, value: guide) in guides.entries) {
            expect(layers[word], contains((guide, 14)));
            expect(
              display[word],
              layers[word]!.where((layer) => layer.$1 != guide).toList(),
            );
          }
          expect(display[102], [(102, 0)]); // ۚ after سَعۡيٗا
          expect(
            _colorGlyphLayers(quranFontAppearance(standaloneSource, mode))[339],
            standalone[339],
          );
        }
        return content.page(44, repo);
      }))!;
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: boundary,
            child: Scaffold(
              body: Directionality(
                textDirection: TextDirection.rtl,
                child: MushafCanvas(
                  size: const Size(390, 800),
                  data: page,
                  repository: repo,
                  selected: null,
                  paper: Colors.white,
                  ink: Colors.black,
                  onSelect: (_) {},
                  onOptions: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final output = Platform.environment['QURAN_CAPTURE_DIR'];
      if (output != null) {
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await Directory(output).create(recursive: true);
          await File(
            '$output/mushaf-page-44.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
        });
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('dark opening page renders pale ink without an outer frame', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final page = MushafPageData.parse(
      2,
      jsonDecode(File('test/fixtures/quran/page2.json').readAsStringSync())
          as Map<String, dynamic>,
      repo,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: boundary,
          child: Scaffold(
            body: MushafCanvas(
              size: const Size(400, 800),
              data: page,
              repository: repo,
              selected: null,
              paper: const Color(0xFF172833),
              ink: Colors.white,
              onSelect: (_) {},
              onOptions: (_) {},
            ),
          ),
        ),
      ),
    );
    final frame = find.byKey(const ValueKey('mushaf-opening-frame-2'));
    expect(frame, findsNothing);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage();
      final pixels = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List();
      var dark = 0, paleInk = 0;
      for (var y = 165; y < 750; y++) {
        for (var x = 45; x < 355; x++) {
          final i = (y * image.width + x) * 4;
          if (pixels[i] < 55 && pixels[i + 1] < 75 && pixels[i + 2] < 90) {
            dark++;
          }
          if (pixels[i] > 235 && pixels[i + 1] > 235 && pixels[i + 2] > 235) {
            paleInk++;
          }
        }
      }
      expect(dark, greaterThan(150000));
      expect(paleInk, greaterThan(500));
      final output = Platform.environment['QURAN_CAPTURE_DIR'];
      if (output != null) {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(output).create(recursive: true);
        await File(
          '$output/mushaf-dark-opening.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
      }
      image.dispose();
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'monochrome ayah medallion keeps the number and a hollow interior',
    (tester) async {
      tester.view.physicalSize = const Size(160, 180);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final page = MushafPageData.parse(
        2,
        jsonDecode(File('test/fixtures/quran/page2.json').readAsStringSync()),
        repo,
      );
      final marker = page.words.firstWhere((word) => word.text == '١');
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: boundary,
            child: ColoredBox(
              color: Colors.white,
              child: Center(
                child: SizedBox(
                  width: 140,
                  height: 150,
                  child: QuranMushafLine(
                    words: [marker],
                    fontFamily: MushafPageData.fontFor(
                      2,
                      QuranPageFont.monochrome,
                    ),
                    fontSize: 100,
                    centered: true,
                    selected: null,
                    repository: repo,
                    onSelect: (_) {},
                    onOptions: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
        var lightInterior = 0, darkInk = 0;
        for (var y = 78; y < 102; y++) {
          for (var x = 68; x < 92; x++) {
            final red = rgba[(y * image.width + x) * 4];
            if (red > 235) lightInterior++;
            if (red < 65) darkInk++;
          }
        }
        image.dispose();
        expect(
          lightInterior,
          greaterThan(100),
          reason:
              'An opaque ink mask fills this light COLR background and hides the number',
        );
        expect(darkInk, greaterThan(10));
      });
      await tester.pumpWidget(const SizedBox());
    },
  );
}

Map<int, List<(int, int)>> _colorGlyphLayers(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  var entry = 12;
  while (data.getUint32(entry) != 0x434F4C52) {
    entry += 16;
  }
  final colr = data.getUint32(entry + 8);
  final bases = colr + data.getUint32(colr + 4);
  final layers = colr + data.getUint32(colr + 8);
  return {
    for (var i = 0; i < data.getUint16(colr + 2); i++)
      data.getUint16(bases + 6 * i): List.generate(
        data.getUint16(bases + 6 * i + 4),
        (j) {
          final layer = data.getUint16(bases + 6 * i + 2) + j;
          return (
            data.getUint16(layers + 4 * layer),
            data.getUint16(layers + 4 * layer + 2),
          );
        },
      ),
  };
}
