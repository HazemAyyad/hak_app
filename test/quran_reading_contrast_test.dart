import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/quran/presentation/quran_widgets.dart';
import 'package:haq_app/features/quran/presentation/quran_tafsir_text.dart';

double contrast(Color first, Color second) {
  final a = first.computeLuminance(), b = second.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

void main() {
  testWidgets(
    'night highlights and tafsir quotations stay legible for every accent',
    (tester) async {
      for (final brightness in Brightness.values) {
        for (final color in AppColor.values) {
          late BuildContext context;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                brightness: brightness,
                extensions: [AppAccent(color, brightness)],
              ),
              home: Builder(
                builder: (value) {
                  context = value;
                  return const SizedBox();
                },
              ),
            ),
          );
          for (final paper in [Colors.black, const Color(0xFF172833)]) {
            final colors = [
              for (final state in QuranVerseHighlight.values)
                quranVerseHighlightColor(context, paper, state),
            ];
            expect(colors.toSet().length, QuranVerseHighlight.values.length);
            for (final background in colors) {
              expect(contrast(background, paper), greaterThanOrEqualTo(1.8));
              expect(
                contrast(const Color(0xFFF2EFE3), background),
                greaterThanOrEqualTo(4.5),
              );
            }
            final quote = quranReadingAccent(context, paper);
            expect(contrast(quote, paper), greaterThanOrEqualTo(4.5));
            const original = 'شرح ﴿رَبِّ زِدْنِي عِلْمًا﴾ شرح';
            final span = quranTafsirSpan(
              original,
              const TextStyle(color: Colors.white),
              quote,
            );
            expect(span.toPlainText(), original);
            final parts = span.children!.cast<TextSpan>();
            expect(parts[1].style!.color, quote);
            expect(parts.first.style, isNull);
          }
        }
      }
    },
  );
}
