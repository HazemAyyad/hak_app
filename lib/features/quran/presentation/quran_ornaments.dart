import 'dart:math' as math;

import 'package:flutter/material.dart';

const _surahNames = [
  'الفاتحة',
  'البقرة',
  'آل عمران',
  'النساء',
  'المائدة',
  'الأنعام',
  'الأعراف',
  'الأنفال',
  'التوبة',
  'يونس',
  'هود',
  'يوسف',
  'الرعد',
  'إبراهيم',
  'الحجر',
  'النحل',
  'الإسراء',
  'الكهف',
  'مريم',
  'طه',
  'الأنبياء',
  'الحج',
  'المؤمنون',
  'النور',
  'الفرقان',
  'الشعراء',
  'النمل',
  'القصص',
  'العنكبوت',
  'الروم',
  'لقمان',
  'السجدة',
  'الأحزاب',
  'سبأ',
  'فاطر',
  'يس',
  'الصافات',
  'ص',
  'الزمر',
  'غافر',
  'فصلت',
  'الشورى',
  'الزخرف',
  'الدخان',
  'الجاثية',
  'الأحقاف',
  'محمد',
  'الفتح',
  'الحجرات',
  'ق',
  'الذاريات',
  'الطور',
  'النجم',
  'القمر',
  'الرحمن',
  'الواقعة',
  'الحديد',
  'المجادلة',
  'الحشر',
  'الممتحنة',
  'الصف',
  'الجمعة',
  'المنافقون',
  'التغابن',
  'الطلاق',
  'التحريم',
  'الملك',
  'القلم',
  'الحاقة',
  'المعارج',
  'نوح',
  'الجن',
  'المزمل',
  'المدثر',
  'القيامة',
  'الإنسان',
  'المرسلات',
  'النبإ',
  'النازعات',
  'عبس',
  'التكوير',
  'الانفطار',
  'المطففين',
  'الانشقاق',
  'البروج',
  'الطارق',
  'الأعلى',
  'الغاشية',
  'الفجر',
  'البلد',
  'الشمس',
  'الليل',
  'الضحى',
  'الشرح',
  'التين',
  'العلق',
  'القدر',
  'البينة',
  'الزلزلة',
  'العاديات',
  'القارعة',
  'التكاثر',
  'العصر',
  'الهمزة',
  'الفيل',
  'قريش',
  'الماعون',
  'الكوثر',
  'الكافرون',
  'النصر',
  'المسد',
  'الإخلاص',
  'الفلق',
  'الناس',
];

/// Small, scalable ornaments leave the reading area free of an outer frame.
/// Their color is supplied by the reading palette, including dark paper.
class QuranSurahOrnament extends StatelessWidget {
  const QuranSurahOrnament({
    super.key,
    required this.surah,
    required this.color,
    required this.paper,
    required this.ink,
  });

  final int surah;
  final Color color, paper, ink;

  static const _widthFactor = .31;
  static const _heightFactor = .76;
  static const _verticalOffset = -.09;

  static String _heading(int surah) =>
      'سورة ${_surahNames[surah - 1]}';

  static TextStyle _headingStyle(Color ink) => TextStyle(
    inherit: false,
    fontFamily: 'HaqQuranHeadings',
    fontSize: 31,
    height: 1.45,
    leadingDistribution: TextLeadingDistribution.even,
    color: ink,
  );

  static void paintHeading(
    Canvas canvas,
    Rect area, {
    required int? surah,
    required Color ink,
    String? fallback,
  }) {
    final heading =
        surah != null && surah >= 1 && surah <= _surahNames.length
        ? _heading(surah)
        : fallback;
    if (heading == null || heading.isEmpty) return;
    final title = TextPainter(
      text: TextSpan(text: heading, style: _headingStyle(ink)),
      textDirection: TextDirection.rtl,
      textScaler: TextScaler.noScaling,
    )..layout();
    final height = area.height * _heightFactor;
    final scale = math.min(
      area.width * _widthFactor / title.width,
      height / title.height,
    );
    final center = area.center + Offset(0, height * _verticalOffset);
    canvas.save();
    canvas.translate(
      center.dx - title.width * scale / 2,
      center.dy - title.height * scale / 2,
    );
    canvas.scale(scale);
    title.paint(canvas, Offset.zero);
    canvas.restore();
    title.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: QuranSurahOrnamentPainter(color: color, paper: paper),
    child: Center(
      child: FractionallySizedBox(
        widthFactor: _widthFactor,
        heightFactor: _heightFactor,
        child: FractionalTranslation(
          translation: const Offset(0, _verticalOffset),
          child: FittedBox(
            child: Text(
              _heading(surah),
              textDirection: TextDirection.rtl,
              textScaler: TextScaler.noScaling,
              style: _headingStyle(ink),
            ),
          ),
        ),
      ),
    ),
  );
}

class QuranSurahOrnamentPainter extends CustomPainter {
  const QuranSurahOrnamentPainter({required this.color, required this.paper});
  final Color color, paper;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1000, size.height / 112);
    final stroke = Paint()
      ..color = color.withValues(alpha: .9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final fill = Paint()
      ..color = Color.alphaBlend(color.withValues(alpha: .10), paper);
    final outer = RRect.fromRectAndRadius(
      const Rect.fromLTWH(1, 1, 998, 110),
      const Radius.circular(9),
    );
    canvas.drawRRect(outer, fill);
    canvas.drawRRect(outer, stroke);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6, 6, 988, 100),
        const Radius.circular(5),
      ),
      stroke..strokeWidth = .8,
    );
    canvas.save();
    canvas.clipRRect(outer);
    for (final mirror in [false, true]) {
      canvas.save();
      if (mirror) {
        canvas.translate(1000, 0);
        canvas.scale(-1, 1);
      }
      _side(canvas, stroke, fill);
      canvas.restore();
    }
    canvas.restore();
    final center = Path()
      ..moveTo(324, 6)
      ..lineTo(676, 6)
      ..cubicTo(695, 6, 691, 22, 709, 26)
      ..cubicTo(730, 29, 713, 46, 740, 56)
      ..cubicTo(713, 66, 730, 83, 709, 86)
      ..cubicTo(691, 90, 695, 106, 676, 106)
      ..lineTo(324, 106)
      ..cubicTo(305, 106, 309, 90, 291, 86)
      ..cubicTo(270, 83, 287, 66, 260, 56)
      ..cubicTo(287, 46, 270, 29, 291, 26)
      ..cubicTo(309, 22, 305, 6, 324, 6)
      ..close();
    canvas.drawPath(
      center,
      Paint()..color = Color.alphaBlend(color.withValues(alpha: .06), paper),
    );
    canvas.drawPath(center, stroke..strokeWidth = 1.7);
    canvas.save();
    canvas.translate(500, 56);
    canvas.scale(.975, .88);
    canvas.translate(-500, -56);
    canvas.drawPath(center, stroke..strokeWidth = .8);
    canvas.restore();
    canvas.restore();
  }

  void _side(Canvas canvas, Paint stroke, Paint fill) {
    // Interlaced foliage around a small flower, mirrored across the cartouche.
    final vine = Path()
      ..moveTo(15, 17)
      ..cubicTo(40, 4, 42, 37, 62, 27)
      ..cubicTo(80, 15, 55, 9, 51, 20)
      ..cubicTo(38, 57, 86, 61, 70, 92)
      ..cubicTo(55, 117, 21, 91, 35, 77)
      ..cubicTo(45, 67, 53, 81, 43, 86)
      ..moveTo(15, 95)
      ..cubicTo(30, 88, 16, 58, 41, 53)
      ..cubicTo(62, 49, 48, 28, 35, 40)
      ..cubicTo(18, 55, 11, 28, 23, 23)
      ..moveTo(170, 18)
      ..cubicTo(206, -7, 224, 38, 195, 39)
      ..cubicTo(177, 38, 184, 19, 195, 25)
      ..cubicTo(226, 47, 246, 12, 268, 17)
      ..cubicTo(289, 21, 269, 38, 256, 31)
      ..cubicTo(235, 17, 230, 56, 254, 56)
      ..cubicTo(278, 56, 271, 80, 254, 73)
      ..cubicTo(239, 65, 224, 98, 206, 91)
      ..cubicTo(191, 85, 206, 72, 217, 81)
      ..moveTo(167, 97)
      ..cubicTo(184, 109, 182, 63, 205, 60)
      ..cubicTo(226, 56, 227, 45, 217, 43)
      ..moveTo(275, 8)
      ..cubicTo(307, 13, 292, 39, 276, 43)
      ..moveTo(276, 69)
      ..cubicTo(296, 76, 309, 98, 276, 104);
    canvas.drawPath(vine, stroke..strokeWidth = 5);
    canvas.drawPath(
      vine,
      Paint()
        ..color = paper
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    for (final spot in const [
      Offset(77, 15),
      Offset(77, 98),
      Offset(232, 15),
      Offset(232, 97),
      Offset(19, 57),
      Offset(279, 56),
    ]) {
      canvas.save();
      canvas.translate(spot.dx, spot.dy);
      final leaf = Path()
        ..moveTo(-9, 0)
        ..quadraticBezierTo(0, -14, 9, 0)
        ..quadraticBezierTo(0, 11, -9, 0)
        ..close();
      canvas.drawPath(leaf, fill);
      canvas.drawPath(leaf, stroke..strokeWidth = 1.1);
      canvas.drawLine(const Offset(-7, 0), const Offset(7, 0), stroke);
      canvas.restore();
    }
    canvas.save();
    canvas.translate(125, 56);
    for (var i = 0; i < 8; i++) {
      canvas.save();
      canvas.rotate(i * math.pi / 4);
      final petal = Path()
        ..moveTo(0, -5)
        ..cubicTo(-22, -13, -24, -46, 0, -43)
        ..cubicTo(24, -46, 22, -13, 0, -5)
        ..close();
      canvas.drawPath(petal, Paint()..color = paper);
      canvas.drawPath(petal, stroke..strokeWidth = 1.6);
      final vein = Path()
        ..moveTo(0, -10)
        ..quadraticBezierTo(-10, -26, 0, -38)
        ..quadraticBezierTo(10, -26, 0, -10);
      canvas.drawPath(vein, stroke..strokeWidth = .8);
      canvas.restore();
    }
    canvas.drawCircle(Offset.zero, 8, fill);
    canvas.drawCircle(Offset.zero, 8, stroke..strokeWidth = 1.3);
    canvas.drawCircle(Offset.zero, 3, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant QuranSurahOrnamentPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.paper != paper;
}

// Keep the marker's diameter and its two side gaps consistent in the physical
// page, reflow and shared cards. Gaps are part of layout, never painted offsets.
double quranAyahMarkerSize(double fontSize) => fontSize;
double quranAyahMarkerGap(double fontSize) => fontSize * .08;
const quranAyahNumberScale = .54;
const quranAyahNumberOpticalOffset = .062;

class QuranAyahOrnament extends StatelessWidget {
  const QuranAyahOrnament({
    super.key,
    required this.number,
    required this.size,
    required this.color,
    required this.ink,
  });
  final String number;
  final double size;
  final Color color, ink;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size * 1.13,
    child: CustomPaint(
      painter: QuranAyahOrnamentPainter(color),
      child: Center(
        child: Transform.translate(
          // Cairo's numeric ink sits above its typographic center.
          offset: Offset(0, size * quranAyahNumberOpticalOffset),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: size * .18),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                number,
                textDirection: TextDirection.ltr,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  inherit: false,
                  fontFamily: 'QuranUI',
                  fontSize: size * quranAyahNumberScale,
                  fontWeight: FontWeight.w600,
                  height: 1,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class QuranAyahOrnamentPainter extends CustomPainter {
  const QuranAyahOrnamentPainter(this.color);
  final Color color;

  // Geometry is identical for every ayah and every size; scale the same path
  // instead of recomputing hundreds of trigonometric points on a new sheet.
  static final Path _outline = _createOutline();
  static Path _createOutline() {
    final outline = Path();
    for (var i = 0; i <= 288; i++) {
      final angle = i * math.pi / 144;
      final radius = 43 + 3.5 * math.cos(12 * angle);
      final point = Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      if (i == 0) {
        outline.moveTo(point.dx, point.dy);
      } else {
        outline.lineTo(point.dx, point.dy);
      }
    }
    return outline..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 100, size.height / 112);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final outline = _outline;
    canvas.drawPath(outline, Paint()..color = color.withValues(alpha: .035));
    canvas.drawPath(outline, stroke);
    canvas.save();
    canvas.scale(.90);
    canvas.drawPath(outline, stroke..strokeWidth = 1);
    canvas.restore();
    canvas.drawOval(
      const Rect.fromLTRB(-32, -35, 32, 35),
      stroke..strokeWidth = 1.1,
    );
    for (var i = 0; i < 12; i++) {
      canvas.save();
      canvas.rotate(i * math.pi / 6);
      final flourish = Path()
        ..moveTo(-7, -34)
        ..cubicTo(-13, -40, -4, -45, 0, -40)
        ..cubicTo(4, -45, 13, -40, 7, -34);
      canvas.drawPath(flourish, stroke..strokeWidth = .9);
      canvas.restore();
    }
    for (final sign in [-1.0, 1.0]) {
      final crown = Path()
        ..moveTo(-9, sign * 46)
        ..quadraticBezierTo(-8, sign * 51, 0, sign * 54)
        ..quadraticBezierTo(8, sign * 51, 9, sign * 46);
      canvas.drawPath(crown, stroke..strokeWidth = 1.2);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant QuranAyahOrnamentPainter oldDelegate) =>
      oldDelegate.color != color;
}
