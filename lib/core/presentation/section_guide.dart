import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app_appearance.dart';
import '../../navigation/feature_routes.dart';
import '../localization/app_localization.dart';

const sectionGuides = <String, (String, String)>{
  'importantDays': (
    'أيام مهمة',
    'تابع المناسبات الهجرية القادمة. افتح أي مناسبة لقراءة تفاصيلها أو مشاركتها أو إضافتها إلى تقويم الهاتف.',
  ),
  'quran': (
    'القرآن الكريم',
    'اختر سورة أو ابحث عن آية. افتح قائمة السور والعلامات من أعلى القارئ، واضغط مطولًا على الآية للتفسير والحفظ والمشاركة. يمكنك اختيار القارئ من المشغّل، والتبديل بين الصفحة الكاملة وعرض الشاشة أفقيًا.',
  ),
  'adhkar': (
    'أذكار المسلم',
    'اختر مجموعتك، والمس نص الذكر أو عدّاده لإنجاز تكرار. عند اكتمال العدد ينتقل القارئ إلى الذكر التالي مع اهتزاز إذا فعّلته. تقدمك محفوظ، ويمكنك إضافة أذكارك أو إزالة ذكر من مجموعتك من قائمة الخيارات.',
  ),
  'tasbih': (
    'المسبحة',
    'اختر ذكرًا والمس العداد للزيادة. اضغط مطولًا للتراجع. يمكنك تغيير الشكل والهدف وإضافة ذكر، وفتح التنبيهات الذكية من الإعدادات. لا يتغير إجمالك عند تغيير شكل المسبحة.',
  ),
  'khatma': (
    'الختمة',
    'ابدأ بخطة وحدد عدد الأيام والتذكير. افتح وردك للقراءة، ثم استخدم علامة القراءة لتحديد آخر آية قرأتها. تصفح الصفحات وحده لا يسجل إنجازًا. يمكنك الخروج ومتابعة الورد لاحقًا.',
  ),
  'sakinah': (
    'سكينة',
    'اختر تمرين التنفس والمدة. تتسع الدائرة للشهيق وتصغر للزفير، وتثبت عند الحبس. زر المعلومات يشرح كل نمط. المس الشاشة لإيقاف التمرين أو متابعته، ويمكن تخصيص أزمنة التنفس من الإعدادات.',
  ),
  'ruqya': (
    'الرقية الشرعية',
    'اقرأ الآيات والأدعية أو شغّل التسجيلات المتاحة. يمكنك إضافة أدعيتك الشخصية لكل مجموعة، وتبقى منفصلة عن النصوص المعتمدة. زر المؤقت يوقف الاستماع بعد المدة المختارة.',
  ),
  'hadith': (
    'الأحاديث النبوية',
    'تصفح أحاديث صحيحي البخاري ومسلم. تُعرض دفعة أولى ويُحمّل المزيد عند التمرير. افتح الحديث لقراءة المتن والشرح والتخريج، ويمكنك البحث والحفظ والمشاركة.',
  ),
  'qibla': (
    'اتجاه القبلة',
    'حدد موقعك أولًا، وأبعد الهاتف عن المغناطيس والمعادن. حرّكه على شكل 8 للمعايرة. اتجاه الحساس وسيلة مساعدة، ويمكن الرجوع إلى الخريطة ومراجعة دقة الموقع.',
  ),
  'feelings': (
    'بماذا تشعر؟',
    'اختر الشعور للوصول إلى الآيات والأدعية المرتبطة به. يمكنك حفظ ما تحتاجه ومشاركته، ويعيدك زر الرجوع إلى الصفحة التي فتحت القسم منها.',
  ),
  'circles': (
    'حلقات الذكر',
    'سجّل الدخول للانضمام إلى الحلقات والمساهمة في هدفها. عدّك الشخصي يبقى منفصلًا عن مساهمة الحلقة، وتخضع المشاركات لصلاحيات وإشراف المجتمع.',
  ),
  'duaTogether': (
    'ادعُ معي',
    'سجّل الدخول لنشر دعاء أو التفاعل مع الأدعية. راجع نص مشاركتك قبل الإرسال. يستطيع المشرف مراجعة المشاركات والبلاغات وإخفاء المخالف منها.',
  ),
  'messages': (
    'رسائل حق',
    'اقرأ الرسائل التي نشرتها إدارة حق. يمكنك حفظها أو مشاركتها، وإعداد إشعارات الرسائل من إعدادات التنبيهات.',
  ),
  'stories': (
    'قصص حق',
    'يعرض هذا القسم القصص التي نشرتها الإدارة. إذا لم توجد قصة منشورة ستظهر حالة خلو واضحة. يمكنك الرجوع إلى هذا الشرح لاحقًا من دليل الأقسام.',
  ),
  'assistant': (
    'المساعد',
    'سجّل الدخول لعرض حالة الخدمة وحدود الاستخدام. أرسل سؤالك بعد مراجعة الاشتراك المتاح. الإجابات آلية ويُرجع إلى أهل الاختصاص عند الحاجة.',
  ),
};

String guideBody(String id, String title) =>
    sectionGuides[id]?.$2 ??
    'تصفح $title واختر المادة لقراءتها. تتوفر خيارات الحفظ والنسخ والمشاركة بحسب نوع المحتوى. ارجع من السهم أو زر الهاتف، ويمكنك إعادة هذا الشرح من دليل الأقسام.';

Future<bool> ensureSectionGuide(
  BuildContext context,
  SharedPreferences? preferences,
  String id,
  String title,
) async {
  if (preferences == null ||
      preferences.getBool('section.guide.v1.$id') == true) {
    return true;
  }
  final result = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      settings: RouteSettings(name: '/guide/$id'),
      builder: (_) => SectionGuidePage(id: id, title: title),
    ),
  );
  if (result == true) await preferences.setBool('section.guide.v1.$id', true);
  return result == true;
}

class SectionGuidePage extends StatefulWidget {
  const SectionGuidePage({super.key, required this.id, required this.title});
  final String id, title;

  @override
  State<SectionGuidePage> createState() => _SectionGuidePageState();
}

class _SectionGuidePageState extends State<SectionGuidePage> {
  final _pages = PageController();
  int _step = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(step);
    } else {
      _pages.animateToPage(
        step,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 380);
    final known = sectionGuides.containsKey(widget.id);
    final args = {'title': widget.title};
    final feature = AppFeature.values
        .where((f) => f.name == widget.id)
        .firstOrNull;
    final pages = [
      (
        context.tr('guide.about'),
        context.tr(
          known ? 'guide.purpose.${widget.id}' : 'guide.purpose.generic',
          args: args,
        ),
        feature?.icon ?? Icons.apps_rounded,
      ),
      (
        context.tr('guide.howTo', fallback: 'طريقة الاستخدام'),
        context.tr(
          known ? 'guide.${widget.id}' : 'guide.generic',
          fallback: guideBody(widget.id, widget.title),
          args: args,
        ),
        Icons.touch_app_outlined,
      ),
    ];
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: colors.background,
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                key: const ValueKey('section-guide-pages'),
                controller: _pages,
                itemCount: pages.length,
                onPageChanged: (step) => setState(() => _step = step),
                itemBuilder: (context, index) {
                  final (title, body, icon) = pages[index];
                  return SingleChildScrollView(
                    key: PageStorageKey(index),
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 476),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _GuideIllustration(
                              key: ValueKey((index, index == _step)),
                              icon: icon,
                              motion: index == _step ? motion : Duration.zero,
                            ),
                            const SizedBox(height: 24),
                            Text(
                              title,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: colors.heading,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              body,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    color: colors.heading,
                                    height: 1.65,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            _controls(context, motion),
          ],
        ),
      ),
    );
  }

  Widget _controls(BuildContext context, Duration motion) {
    final colors = AppPalette.of(context);
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 524),
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var index = 0; index < 2; index++)
                  Semantics(
                    selected: index == _step,
                    child: IconButton(
                      tooltip: context.tr(
                        'guide.step',
                        args: {'number': index + 1},
                      ),
                      onPressed: () => _goTo(index),
                      icon: AnimatedContainer(
                        duration: motion,
                        width: index == _step ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: index == _step
                              ? colors.tealHeading
                              : colors.muted,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Row(
              children: [
                if (_step == 1) ...[
                  TextButton(
                    onPressed: () => _goTo(0),
                    child: Text(context.tr('guide.previous')),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton(
                    key: ValueKey(
                      _step == 0
                          ? 'section-guide-next'
                          : 'section-guide-continue',
                    ),
                    onPressed: _step == 0
                        ? () => _goTo(1)
                        : () => Navigator.pop(context, true),
                    child: Text(
                      _step == 0
                          ? context.tr('guide.next')
                          : context.tr('common.continue', fallback: 'متابعة'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideIllustration extends StatelessWidget {
  const _GuideIllustration({
    super.key,
    required this.icon,
    required this.motion,
  });
  final IconData icon;
  final Duration motion;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return ExcludeSemantics(
      child: Container(
        height: 164,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.paleTeal, colors.surface],
          ),
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            for (final diameter in [116.0, 147.0, 164.0])
              SizedBox.square(
                dimension: diameter,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.tealHeading.withValues(alpha: .14),
                    ),
                  ),
                ),
              ),
            Align(
              alignment: const Alignment(.64, -.55),
              child: Icon(Icons.auto_awesome, color: colors.gold, size: 22),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: motion == Duration.zero ? 1 : 0, end: 1),
              duration: motion,
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.scale(scale: .75 + .25 * value, child: child),
              ),
              child: Material(
                color: colors.surface,
                borderRadius: BorderRadius.circular(26),
                child: SizedBox.square(
                  dimension: 84,
                  child: Icon(icon, color: colors.tealHeading, size: 44),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionGuideDirectory extends StatelessWidget {
  const SectionGuideDirectory({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        context.tr('requested.guideDirectory', fallback: 'دليل أقسام حق'),
      ),
    ),
    body: ListView(
      children: [
        for (final entry in sectionGuides.entries)
          ListTile(
            title: Text(
              context.tr('feature.${entry.key}', fallback: entry.value.$1),
            ),
            leading: const Icon(Icons.help_outline),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => SectionGuidePage(
                  id: entry.key,
                  title: context.tr(
                    'feature.${entry.key}',
                    fallback: entry.value.$1,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
