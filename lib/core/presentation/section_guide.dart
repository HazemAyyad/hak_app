import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
      preferences.getBool('section.guide.v1.$id') == true)
    return true;
  final result = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      settings: RouteSettings(name: '/guide/$id'),
      builder: (_) => SectionGuidePage(id: id, title: title),
    ),
  );
  if (result == true) await preferences.setBool('section.guide.v1.$id', true);
  return result == true;
}

class SectionGuidePage extends StatelessWidget {
  const SectionGuidePage({super.key, required this.id, required this.title});
  final String id, title;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.info_outline, size: 64),
        const SizedBox(height: 24),
        Text(
          context.tr('guide.howTo', fallback: 'طريقة الاستخدام'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        Text(
          sectionGuides.containsKey(id)
              ? context.tr('guide.$id', fallback: guideBody(id, title))
              : context.tr(
                  'guide.generic',
                  fallback: guideBody(id, title),
                  args: {'title': title},
                ),
          style: const TextStyle(fontSize: 18, height: 1.8),
        ),
        const SizedBox(height: 32),
        FilledButton(
          key: const ValueKey('section-guide-continue'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('common.continue', fallback: 'متابعة')),
        ),
      ],
    ),
  );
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
