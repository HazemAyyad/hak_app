import 'dart:convert';
import 'bundled_localization.dart';
import 'locale_formats.dart';

// Local additions can ship without invalidating previously signed language packs.
const _localUi = <String, Map<String, String>>{
  'reminder.friday.schedule': {
    'ar': 'تذكيرات الكهف والصلاة على النبي ﷺ والدعاء حسب مواقيت الصلاة',
    'en':
        'Al-Kahf, blessings upon the Prophet, and supplication reminders based on prayer times',
    'tr': 'Namaz vakitlerine göre Kehf suresi, salavat ve dua hatırlatmaları',
  },
  'reminder.friday.kahf.title': {
    'ar': 'قراءة سورة الكهف',
    'en': 'Read Surah Al-Kahf',
    'tr': 'Kehf suresini oku',
  },
  'reminder.friday.kahf.body': {
    'ar': 'تذكير بقراءة سورة الكهف اليوم',
    'en': 'A reminder to read Surah Al-Kahf today.',
    'tr': 'Bugün Kehf suresini okumayı hatırla.',
  },
  'reminder.friday.salawat.title': {
    'ar': 'الصلاة على النبي ﷺ',
    'en': 'Blessings upon the Prophet ﷺ',
    'tr': 'Peygamberimize ﷺ salavat',
  },
  'reminder.friday.salawat.body': {
    'ar': 'اللهم صلِّ وسلِّم على نبينا محمد',
    'en': 'O Allah, send blessings and peace upon our Prophet Muhammad.',
    'tr': 'Allah’ım, Peygamberimiz Muhammed’e salât ve selâm eyle.',
  },
  'reminder.friday.dua.title': {
    'ar': 'الدعاء يوم الجمعة',
    'en': 'Friday supplication',
    'tr': 'Cuma günü duası',
  },
  'reminder.friday.dua.body': {
    'ar': 'خُذ لحظة للدعاء واسأل الله من فضله',
    'en': 'Take a moment to make dua and ask Allah for His bounty.',
    'tr': 'Dua etmeye vakit ayır ve Allah’tan lütfunu iste.',
  },
  'settings.showSmartSnooze': {
    'ar': 'إظهار زر التأجيل',
    'en': 'Show snooze button',
    'tr': 'Ertele düğmesini göster',
  },
  'settings.showSmartSnoozeHelp': {
    'ar': 'يظهر الزر في التنبيهات الذكية. عند إخفائه تبقى مدة التأجيل محفوظة.',
    'en': 'Applies to smart reminders. Hiding the button keeps your saved snooze duration.',
    'tr': 'Akıllı hatırlatmalar için geçerlidir. Düğmeyi gizlediğinizde erteleme süreniz korunur.',
  },
  'feature.importantDays': {
    'ar': 'أيام مهمة',
    'en': 'Important days',
    'tr': 'Önemli günler',
  },
  'feature.description.importantDays': {
    'ar': 'المناسبات الهجرية والتقويم',
    'en': 'Hijri occasions and calendar dates',
    'tr': 'Hicrî günler ve takvim tarihleri',
  },
  'guide.purpose.importantDays': {
    'ar': 'اعرف تاريخ اليوم الهجري وأقرب مناسبة، وتصفّح المواعيد القادمة.',
    'en':
        'See today’s Hijri date and the next occasion, and browse upcoming dates.',
    'tr':
        'Bugünün hicrî tarihini ve sıradaki önemli günü görün, yaklaşan tarihlere göz atın.',
  },
  'guide.importantDays': {
    'ar':
        'تابع المناسبات الهجرية القادمة. افتح أي مناسبة لقراءة تفاصيلها أو مشاركتها أو إضافتها إلى تقويم الهاتف.',
    'en':
        'Follow upcoming Hijri occasions. Open an occasion to read about it, share it, or add it to your calendar.',
    'tr':
        'Yaklaşan hicrî günleri takip edin. Ayrıntıları okumak, paylaşmak veya takvime eklemek için bir günü açın.',
  },
  'importantDays.today': {'ar': 'اليوم', 'en': 'Today', 'tr': 'Bugün'},
  'importantDays.tomorrow': {'ar': 'غدًا', 'en': 'Tomorrow', 'tr': 'Yarın'},
  'importantDays.next': {
    'ar': 'المناسبة القادمة',
    'en': 'Next occasion',
    'tr': 'Sıradaki gün',
  },
  'importantDays.twoDays': {
    'ar': 'بعد يومين',
    'en': 'In 2 days',
    'tr': '2 gün sonra',
  },
  'importantDays.fewDays': {
    'ar': 'بعد {days} أيام',
    'en': 'In {days} days',
    'tr': '{days} gün sonra',
  },
  'importantDays.inDays': {
    'ar': 'بعد {days} يومًا',
    'en': 'In {days} days',
    'tr': '{days} gün sonra',
  },
  'importantDays.year': {
    'ar': '{year} هـ',
    'en': '{year} AH',
    'tr': 'Hicrî {year}',
  },
  'importantDays.unavailable': {
    'ar': 'تعذّر حساب المناسبات لهذا التاريخ.',
    'en': 'Occasions are unavailable for this date.',
    'tr': 'Bu tarih için önemli günler hesaplanamadı.',
  },
  'importantDays.dateNote': {
    'ar':
        'التواريخ الميلادية تقديرية، وقد تختلف بحسب ثبوت الهلال. تبدأ الليالي الهجرية عند مغرب اليوم السابق للتاريخ المعروض.',
    'en':
        'Gregorian dates are estimates and may vary with moon sightings. Hijri nights begin at sunset on the evening before the date shown.',
    'tr':
        'Miladî tarihler tahminidir ve hilalin görülmesine göre değişebilir. Hicrî geceler, gösterilen tarihten önceki günün akşamında başlar.',
  },
  'importantDays.calendarEstimate': {
    'ar': 'التواريخ الميلادية تقديرية وقد تختلف بحسب ثبوت الهلال.',
    'en': 'Gregorian dates are estimates and may vary with moon sightings.',
    'tr': 'Miladî tarihler tahminidir ve hilalin görülmesine göre değişebilir.',
  },
  'importantDays.calendar': {
    'ar': 'أضف إلى التقويم',
    'en': 'Add to calendar',
    'tr': 'Takvime ekle',
  },
  'importantDays.share': {'ar': 'شارك', 'en': 'Share', 'tr': 'Paylaş'},
  'importantDays.calendarFailed': {
    'ar': 'تعذّر فتح التقويم أو مشاركة ملف الموعد.',
    'en': 'Couldn’t open the calendar or share the event file.',
    'tr': 'Takvim açılamadı veya etkinlik dosyası paylaşılamadı.',
  },
  'importantDays.shareFailed': {
    'ar': 'تعذّرت مشاركة المناسبة.',
    'en': 'Couldn’t share the occasion.',
    'tr': 'Önemli gün paylaşılamadı.',
  },
  'importantDays.hijriNewYear': {
    'ar': 'رأس السنة الهجرية',
    'en': 'Hijri New Year',
    'tr': 'Hicrî yılbaşı',
  },
  'importantDays.hijriNewYear.details': {
    'ar':
        'يوافق أول أيام المحرّم بداية سنة هجرية جديدة. يقوم التقويم الهجري على الشهور القمرية ويرتبط عدّ سنواته بهجرة النبي صلى الله عليه وسلم.',
    'en':
        'The first day of Muharram begins a new Hijri year. The Hijri calendar follows lunar months and counts years from the era of the Prophet’s migration.',
    'tr':
        'Muharrem ayının ilk günü yeni bir hicrî yılın başlangıcıdır. Hicrî takvim ayın döngülerini esas alır ve yılları Hz. Peygamber’in hicretiyle ilişkilendirir.',
  },
  'importantDays.ashura': {
    'ar': 'يوم عاشوراء',
    'en': 'Day of Ashura',
    'tr': 'Âşûrâ günü',
  },
  'importantDays.ashura.details': {
    'ar':
        'عاشوراء هو اليوم العاشر من المحرّم، وصيامه من السنن. يُستحب صيام التاسع معه.',
    'en':
        'Ashura is the tenth day of Muharram. Fasting it is a Sunnah, and fasting the ninth alongside it is recommended.',
    'tr':
        'Âşûrâ, Muharrem’in onuncu günüdür. Bu gün oruç tutmak sünnettir. Dokuzuncu günü de oruçla geçirmek tavsiye edilir.',
  },
  'importantDays.mawlid': {
    'ar': 'المولد النبوي',
    'en': 'Prophet’s birth',
    'tr': 'Mevlid',
  },
  'importantDays.mawlid.details': {
    'ar':
        'يُذكر مولد النبي صلى الله عليه وسلم في 12 ربيع الأول على قول مشهور. اختلف أهل السيرة في تحديد يوم مولده من الشهر.',
    'en':
        'The Prophet’s birth is associated with 12 Rabi al-Awwal in a widely known account. Biographers differ on the exact day of the month.',
    'tr':
        'Yaygın bir görüşe göre Hz. Peygamber’in doğumu 12 Rebîülevvel ile ilişkilendirilir. Siyer âlimleri ayın tam günü hakkında farklı görüşler bildirmiştir.',
  },
  'importantDays.israMiraj': {
    'ar': 'ليلة الإسراء والمعراج',
    'en': 'Night of Isra and Mi’raj',
    'tr': 'İsrâ ve Miraç gecesi',
  },
  'importantDays.israMiraj.details': {
    'ar':
        'الإسراء هو رحلة النبي صلى الله عليه وسلم إلى المسجد الأقصى، ثم كان المعراج إلى السماوات. ارتبطت الذكرى في التقويم بليلة 27 رجب، وتاريخ وقوعها مختلف فيه.',
    'en':
        'The Isra was the Prophet’s night journey to Al-Aqsa Mosque, followed by his ascent in the Mi’raj. Calendars commonly mark the occasion on 27 Rajab, though the historical date is disputed.',
    'tr':
        'İsrâ, Hz. Peygamber’in Mescid-i Aksâ’ya gece yolculuğu, Miraç ise semaya yükselişidir. Takvimlerde genellikle 27 Receb gecesi gösterilir. Tarihî günü konusunda farklı görüşler vardır.',
  },
  'importantDays.midShaban': {
    'ar': 'ليلة النصف من شعبان',
    'en': 'Mid-Sha‘ban night',
    'tr': 'Şaban’ın yarısı gecesi',
  },
  'importantDays.midShaban.details': {
    'ar':
        'هي الليلة التي تسبق اليوم الخامس عشر من شعبان. اختلف العلماء في ثبوت بعض ما ورد في فضلها.',
    'en':
        'This is the night before the fifteenth day of Sha‘ban. Scholars differ on the reliability of some reports about its merits.',
    'tr':
        'Şaban ayının on beşinci gününden önceki gecedir. Âlimler fazileti hakkında nakledilen bazı rivayetlerin sıhhati konusunda farklı görüşler bildirmiştir.',
  },
  'importantDays.ramadan': {
    'ar': 'بداية رمضان',
    'en': 'Start of Ramadan',
    'tr': 'Ramazan başlangıcı',
  },
  'importantDays.ramadan.details': {
    'ar':
        'رمضان شهر الصيام، وفيه نزل القرآن. يبدأ صيام الشهر بعد ثبوت دخوله بحسب إعلان الجهة المعتمدة في بلدك.',
    'en':
        'Ramadan is the month of fasting and the month in which the Quran was revealed. Follow your local authority’s announcement for the start of fasting.',
    'tr':
        'Ramazan oruç ayıdır ve Kur’an bu ayda indirilmiştir. Oruca başlamak için bulunduğunuz yerdeki yetkili kurumun duyurusunu takip edin.',
  },
  'importantDays.lastTenNights': {
    'ar': 'العشر الأواخر وليلة القدر',
    'en': 'Last ten nights and Laylat al-Qadr',
    'tr': 'Son on gece ve Kadir Gecesi',
  },
  'importantDays.lastTenNights.details': {
    'ar':
        'تبدأ العشر الأواخر مع ليلة 21 رمضان. تُلتمس ليلة القدر في الليالي الوترية من العشر الأواخر.',
    'en':
        'The last ten nights begin on the eve of 21 Ramadan. Seek Laylat al-Qadr on the odd nights of this period.',
    'tr':
        'Son on gece, Ramazan’ın 21. gününden önceki akşam başlar. Kadir Gecesi bu dönemin tek sayılı gecelerinde aranır.',
  },
  'importantDays.eidAlFitr': {
    'ar': 'عيد الفطر',
    'en': 'Eid al-Fitr',
    'tr': 'Ramazan Bayramı',
  },
  'importantDays.eidAlFitr.details': {
    'ar':
        'يأتي عيد الفطر في أول شوّال بعد انقضاء رمضان. يتأكد موعده بعد ثبوت دخول شوّال.',
    'en':
        'Eid al-Fitr falls on 1 Shawwal after Ramadan ends. Its date is confirmed when Shawwal begins.',
    'tr':
        'Ramazan Bayramı, Ramazan’ın ardından 1 Şevval’de başlar. Tarihi, Şevval ayının başlangıcıyla kesinleşir.',
  },
  'importantDays.sacredMonths': {
    'ar': 'بداية الأشهر الحرم المتتابعة',
    'en': 'Start of the consecutive sacred months',
    'tr': 'Ardışık haram ayların başlangıcı',
  },
  'importantDays.sacredMonths.details': {
    'ar':
        'ذو القعدة أول ثلاثة أشهر حرم متتابعة، يليه ذو الحجة ثم المحرّم. ورجب هو الشهر الحرام الرابع.',
    'en':
        'Dhu al-Qi‘dah begins three consecutive sacred months, followed by Dhu al-Hijjah and Muharram. Rajab is the fourth sacred month.',
    'tr':
        'Zilkade, birbirini izleyen üç haram ayın ilkidir. Ardından Zilhicce ve Muharrem gelir. Receb dördüncü haram aydır.',
  },
  'importantDays.hajj': {
    'ar': 'بداية مناسك الحج',
    'en': 'Start of the Hajj rites',
    'tr': 'Hac ibadetinin başlangıcı',
  },
  'importantDays.hajj.details': {
    'ar':
        'تبدأ أعمال الحج في اليوم الثامن من ذي الحجة، وهو يوم التروية، ويتوجّه فيه الحجاج إلى منى. تُعتمد مواعيد المناسك وفق إعلان الجهات المسؤولة عن الحج.',
    'en':
        'The Hajj rites begin on 8 Dhu al-Hijjah, the Day of Tarwiyah, when pilgrims go to Mina. Follow the Hajj authorities for confirmed dates.',
    'tr':
        'Hac ibadetinin menâsiki, hacıların Mina’ya yöneldiği 8 Zilhicce’de, Terviye günü başlar. Kesin tarihler için yetkili hac kurumlarının duyuruları esas alınır.',
  },
  'importantDays.arafah': {
    'ar': 'يوم عرفة',
    'en': 'Day of Arafah',
    'tr': 'Arefe günü',
  },
  'importantDays.arafah.details': {
    'ar':
        'في التاسع من ذي الحجة يقف الحجاج بعرفة. ومن السنن لغير الحاج صيام يوم عرفة.',
    'en':
        'On 9 Dhu al-Hijjah, Hajj pilgrims gather at Arafah. Fasting the Day of Arafah is a Sunnah for those who are not performing Hajj.',
    'tr':
        'Hacılar 9 Zilhicce’de Arafat’ta vakfe yapar. Hacda olmayanların Arefe günü oruç tutması sünnettir.',
  },
  'importantDays.eidAlAdha': {
    'ar': 'عيد الأضحى',
    'en': 'Eid al-Adha',
    'tr': 'Kurban Bayramı',
  },
  'importantDays.eidAlAdha.details': {
    'ar':
        'يوافق عيد الأضحى العاشر من ذي الحجة، ويُسمّى يوم النحر. فيه صلاة العيد وتبدأ أيام ذبح الأضاحي.',
    'en':
        'Eid al-Adha falls on 10 Dhu al-Hijjah. The Eid prayer takes place that day and the days of sacrifice begin.',
    'tr':
        'Kurban Bayramı 10 Zilhicce’de başlar. O gün bayram namazı kılınır ve kurban kesme günleri başlar.',
  },
  'adhkar.remindersMenu': {
    'ar': 'التذكيرات',
    'en': 'Reminders',
    'tr': 'Hatırlatıcılar',
  },
  'adhkar.findGroups': {
    'ar': 'بحث في الأذكار',
    'en': 'Search remembrances',
    'tr': 'Zikirlerde ara',
  },
  'adhkar.libraryMenu': {
    'ar': 'محفوظاتي وأذكاري',
    'en': 'Saved and personal remembrances',
    'tr': 'Kaydedilen ve kişisel zikirler',
  },
  'guide.about': {
    'ar': 'عن القسم',
    'en': 'About this section',
    'tr': 'Bu bölüm hakkında',
  },
  'guide.next': {'ar': 'التالي', 'en': 'Next', 'tr': 'İleri'},
  'guide.previous': {'ar': 'السابق', 'en': 'Previous', 'tr': 'Önceki'},
  'guide.step': {
    'ar': 'خطوة {number} من 2',
    'en': 'Step {number} of 2',
    'tr': '2 adımdan {number}. adım',
  },
  'guide.purpose.quran': {
    'ar': 'اقرأ القرآن واستمع لتلاوته، وارجع إلى موضعك في أي وقت.',
    'en': 'Read and listen to the Quran, then return to where you stopped.',
    'tr': 'Kur’an oku, dinle ve kaldığın yerden devam et.',
  },
  'guide.purpose.adhkar': {
    'ar': 'تابع أذكار الصباح والمساء والنوم، واعرف ما أنجزته من كل مجموعة.',
    'en':
        'Read your morning, evening and bedtime remembrances and track each set.',
    'tr': 'Sabah, akşam ve uyku zikirlerini oku ve ilerlemeni gör.',
  },
  'guide.purpose.tasbih': {
    'ar': 'عدّ أذكارك وحدّد هدفًا يمكنك متابعته يوميًا.',
    'en': 'Count your remembrances and follow a daily goal.',
    'tr': 'Zikirlerini say ve günlük hedefini takip et.',
  },
  'guide.purpose.khatma': {
    'ar': 'قسّم قراءة القرآن على أيامك وتابع تقدمك حتى تتم الختمة.',
    'en':
        'Spread your Quran reading across days and track your khatma to completion.',
    'tr': 'Kur’an okumalarını günlere böl ve hatim ilerlemeni takip et.',
  },
  'guide.purpose.sakinah': {
    'ar': 'خذ وقتًا قصيرًا للذكر مع تمرين تنفّس بإيقاع تختاره.',
    'en':
        'Take a short pause for remembrance with a breathing rhythm you choose.',
    'tr': 'Seçtiğin nefes ritmiyle zikre kısa bir mola ayır.',
  },
  'guide.purpose.ruqya': {
    'ar': 'تجد هنا آيات الرقية وأدعيتها للقراءة والاستماع.',
    'en': 'Find ruqyah verses and supplications to read or listen to.',
    'tr': 'Rukye ayet ve dualarını oku ya da dinle.',
  },
  'guide.purpose.hadith': {
    'ar': 'اطّلع على الأحاديث النبوية ومعانيها ومصادرها.',
    'en': 'Explore prophetic hadith, their meanings and sources.',
    'tr': 'Peygamber hadislerini, anlamlarını ve kaynaklarını keşfet.',
  },
  'guide.purpose.qibla': {
    'ar': 'استعن بالبوصلة لمعرفة اتجاه الكعبة من موقعك.',
    'en':
        'Use the compass to find the direction of the Kaaba from your location.',
    'tr': 'Bulunduğun yerden Kâbe yönünü pusulayla bul.',
  },
  'guide.purpose.feelings': {
    'ar': 'اعثر على آيات وأدعية تناسب ما تشعر به الآن.',
    'en': 'Find verses and supplications for how you feel right now.',
    'tr': 'Şu anki duyguna uygun ayet ve duaları bul.',
  },
  'guide.purpose.circles': {
    'ar': 'شارك في هدف ذكر جماعي وتابع مساهمتك الشخصية.',
    'en': 'Join a shared remembrance goal and track your own contribution.',
    'tr': 'Ortak bir zikir hedefine katıl ve kendi katkını takip et.',
  },
  'guide.purpose.duaTogether': {
    'ar': 'اطلب الدعاء من مجتمع حق وادعُ للآخرين.',
    'en': 'Ask the Haq community for prayers and pray for others.',
    'tr': 'Hak topluluğundan dua iste ve başkaları için dua et.',
  },
  'guide.purpose.messages': {
    'ar': 'تابع رسائل حق واقرأ ما يُنشر فيها من تذكيرات.',
    'en': 'Read reminders and messages published by Haq.',
    'tr': 'Hak tarafından yayımlanan hatırlatmaları ve mesajları oku.',
  },
  'guide.purpose.stories': {
    'ar': 'اقرأ القصص والعِبر التي تنشرها إدارة حق.',
    'en': 'Read stories and reflections published by Haq.',
    'tr': 'Hak tarafından yayımlanan hikâyeleri ve ibretleri oku.',
  },
  'guide.purpose.assistant': {
    'ar': 'اطرح أسئلتك على مساعد حق ضمن الخيارات المتاحة لحسابك.',
    'en':
        'Ask the Haq assistant questions within the options available to your account.',
    'tr': 'Hesabındaki seçenekler kapsamında Hak asistanına soru sor.',
  },
  'guide.purpose.generic': {
    'ar': 'تعرّف على ما يقدّمه قسم «{title}» وكيف تستفيد منه.',
    'en': 'See what {title} offers and how to use it.',
    'tr': '{title} bölümünün sunduklarını ve nasıl kullanıldığını öğren.',
  },
  'sakinah.hint.relaxing': {
    'ar':
        'شهيق 4 ثوانٍ، ثم حبس 7 ثوانٍ، ثم زفير بطيء 8 ثوانٍ. تبدأ الدورة التالية بعد الزفير مباشرة.',
    'en':
        'Breathe in for 4 seconds, hold for 7, then breathe out slowly for 8. Start the next cycle as soon as the exhale ends.',
    'tr':
        '4 saniye nefes al, 7 saniye tut, ardından 8 saniyede yavaşça ver. Nefes vermenin hemen ardından yeni döngüye başla.',
  },
  'sakinah.hint.box': {
    'ar':
        'أربع مراحل متساوية، كل مرحلة 4 ثوانٍ. خذ شهيقًا، ثم احبس النفس، ثم أخرجه، ثم توقّف قليلًا قبل الشهيق التالي.',
    'en':
        'Four equal phases of 4 seconds each. Breathe in, hold, breathe out, then pause before the next inhale.',
    'tr':
        'Her biri 4 saniye süren dört eşit aşama. Nefes al, tut, ver, ardından bir sonraki nefesten önce bekle.',
  },
  'sakinah.hint.coherent': {
    'ar':
        'شهيق 5 ثوانٍ وزفير 5 ثوانٍ. إيقاع متواصل من دون حبس النفس، بمعدّل ست دورات في الدقيقة.',
    'en':
        'Breathe in for 5 seconds and out for 5. This makes six steady cycles per minute without holding your breath.',
    'tr':
        '5 saniyede nefes al, 5 saniyede ver. Nefesini tutmadan dakikada altı düzenli döngü yap.',
  },
  'sakinah.hint.custom': {
    'ar':
        'حدّد مدة الشهيق والزفير وفترتي الحبس بما يناسبك. ضع مدة الحبس صفرًا لتخطّي تلك المرحلة.',
    'en':
        'Choose the length of the inhale, exhale, and both holds. Set either hold to zero to skip that phase.',
    'tr':
        'Nefes alma, verme ve iki bekleme süresini kendine göre ayarla. Bir beklemeyi atlamak için süresini sıfır yap.',
  },
  'prayer.chooseAdhanForAll': {
    'ar': 'اختيار صوت الأذان لكل الصلوات',
    'en': 'Choose the adhan sound for all prayers',
    'tr': 'Tüm namazlar için ezan sesi seç',
  },
  'quran.playSurah': {
    'ar': 'تشغيل سورة {name}',
    'en': 'Play Surah {name}',
    'tr': '{name} suresini oynat',
  },
  'quran.pauseSurah': {
    'ar': 'إيقاف سورة {name} مؤقتًا',
    'en': 'Pause Surah {name}',
    'tr': '{name} suresini duraklat',
  },
  'khatma.showMushafPages': {
    'ar': 'عرض صفحات المصحف',
    'en': 'Show Mushaf pages',
    'tr': 'Mushaf sayfalarını göster',
  },
  'khatma.showContinuousText': {
    'ar': 'عرض النص المتصل',
    'en': 'Show continuous text',
    'tr': 'Kesintisiz metni göster',
  },
  'khatma.saveStoppingPlace': {
    'ar': 'حفظ مكان التوقف',
    'en': 'Save stopping place',
    'tr': 'Okuma konumunu kaydet',
  },
  'khatma.finishPortion': {
    'ar': 'إنهاء القسم',
    'en': 'Finish portion',
    'tr': 'Bölümü bitir',
  },
  'khatma.pageSaveHelp': {
    'ar': 'اضغط على آخر آية قرأتها، ثم اضغط «حفظ مكان التوقف».',
    'en': 'Tap the last verse you read, then tap Save stopping place.',
    'tr':
        'Okuduğunuz son ayete, ardından Okuma konumunu kaydet düğmesine dokunun.',
  },
  'session.elapsed': {
    'ar': 'مدة الجلسة {duration}',
    'en': 'Session duration {duration}',
    'tr': 'Oturum süresi {duration}',
  },
  'session.leaveQuestion': {
    'ar': 'هل أنت متأكد من مغادرة جلسة القراءة؟',
    'en': 'Are you sure you want to leave this reading session?',
    'tr': 'Okuma oturumundan ayrılmak istediğinizden emin misiniz?',
  },
  'session.keepReading': {
    'ar': 'متابعة القراءة',
    'en': 'Keep reading',
    'tr': 'Okumaya devam et',
  },
  'session.leave': {'ar': 'مغادرة', 'en': 'Leave', 'tr': 'Ayrıl'},
  'community.push.description': {
    'ar': 'تنبيه عند وصول رسالة جديدة، حتى والتطبيق مغلق.',
    'en': 'Get notified of new messages, even when the app is closed.',
    'tr': 'Uygulama kapalıyken bile yeni mesajlardan haberdar olun.',
  },
  'community.push.updating': {
    'ar': 'جارٍ تحديث إعداد الإشعارات…',
    'en': 'Updating notification settings…',
    'tr': 'Bildirim ayarları güncelleniyor…',
  },
  'community.push.unavailable': {
    'ar': 'الإشعارات غير متاحة في هذا الإصدار.',
    'en': 'Notifications are unavailable in this version.',
    'tr': 'Bu sürümde bildirimler kullanılamıyor.',
  },
  'community.push.enableFailed': {
    'ar': 'تعذّر تفعيل الإشعارات. تحقق من اتصال الإنترنت وأعد المحاولة.',
    'en':
        'Unable to enable notifications. Check your internet connection and try again.',
    'tr':
        'Bildirimler etkinleştirilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.',
  },
  'community.push.soundHelp': {
    'ar':
        'اختر صوت التنبيه أثناء فتح الرسائل. لتلقي إشعارات عند إغلاق التطبيق، فعّل إشعارات الرسائل من أعلى الصفحة.',
    'en':
        'Choose the alert sound while viewing messages. For notifications when the app is closed, enable message notifications at the top of the page.',
    'tr':
        'Mesajları görüntülerken uyarı sesini seçin. Uygulama kapalıyken bildirim almak için sayfanın üstünden mesaj bildirimlerini etkinleştirin.',
  },
  'prayer.mosqueDirections': {
    'ar': 'اتجاهات الوصول',
    'en': 'Directions',
    'tr': 'Yol tarifi',
  },
  'prayer.mosquesOnMap': {
    'ar': 'عرض المساجد على الخريطة',
    'en': 'Show mosques on the map',
    'tr': 'Camileri haritada göster',
  },
  'prayer.mosqueDirectionsHint': {
    'ar':
        'اضغط على المسجد لعرض الطريق من موقعك الحالي في خرائط جوجل، ثم اختر المشي أو السيارة. فعّل إذن الموقع في الخرائط لإظهار موقعك.',
    'en':
        'Tap a mosque for directions from your current location in Google Maps, then choose walking or driving. Enable location access in Maps to show your position.',
    'tr':
        'Google Maps’te mevcut konumunuzdan yol tarifi için camiye dokunun, ardından yürüyüş veya araç seçin. Konumunuzu göstermek için Maps’e konum izni verin.',
  },
  'common.loadingContent': {
    'ar': 'جارٍ تحميل المحتوى',
    'en': 'Loading content',
    'tr': 'İçerik yükleniyor',
  },
  'prayer.firstLocationTitle': {
    'ar': 'حدّد موقعك للصلاة والقبلة',
    'en': 'Set your location for prayer and Qibla',
    'tr': 'Namaz ve kıble için konumunuzu belirleyin',
  },
  'prayer.firstLocationBody': {
    'ar':
        'استخدم موقع جهازك بإذنك، أو اختر مدينتك يدويًا لعرض المواقيت واتجاه القبلة.',
    'en':
        'Use your device location with your permission, or choose a city to see prayer times and the Qibla direction.',
    'tr':
        'Namaz vakitleri ve kıble yönü için konum izni verin veya şehrinizi seçin.',
  },
  'prayer.locationLater': {'ar': 'لاحقًا', 'en': 'Later', 'tr': 'Daha sonra'},
  'prayer.chooseCity': {
    'ar': 'اختر المدينة',
    'en': 'Choose a city',
    'tr': 'Şehir seç',
  },
  'prayer.useDeviceLocation': {
    'ar': 'استخدم موقع الجهاز',
    'en': 'Use device location',
    'tr': 'Cihaz konumunu kullan',
  },
  'prayer.openLocationSettings': {
    'ar': 'فتح إعدادات الموقع',
    'en': 'Open location settings',
    'tr': 'Konum ayarlarını aç',
  },
  'prayer.customMethod': {
    'ar': 'حساب مخصص',
    'en': 'Custom calculation',
    'tr': 'Özel hesaplama',
  },
  'prayer.fajrAngle': {
    'ar': 'زاوية الفجر بالدرجات',
    'en': 'Fajr angle in degrees',
    'tr': 'Derece olarak imsak açısı',
  },
  'prayer.ishaAngle': {
    'ar': 'زاوية العشاء بالدرجات',
    'en': 'Isha angle in degrees',
    'tr': 'Derece olarak yatsı açısı',
  },
  'prayer.ishaInterval': {
    'ar': 'مدة العشاء بعد المغرب بالدقائق',
    'en': 'Minutes from Maghrib to Isha',
    'tr': 'Akşam ile yatsı arasındaki dakika',
  },
  'prayer.ishaIntervalHelp': {
    'ar':
        'أدخل 0 لاستخدام زاوية العشاء. أي قيمة أخرى تحسب العشاء بعد المغرب بالمدة المحددة.',
    'en':
        'Enter 0 to use the Isha angle. A positive value sets Isha that many minutes after Maghrib.',
    'tr':
        'Yatsı açısını kullanmak için 0 girin. Pozitif değer yatsıyı akşamdan bu kadar dakika sonra ayarlar.',
  },
  'prayer.invalidAngle': {
    'ar': 'أدخل زاوية أكبر من 0 وحتى 30 درجة.',
    'en': 'Enter an angle greater than 0 and up to 30 degrees.',
    'tr': '0 dereceden büyük ve en fazla 30 derece olan bir açı girin.',
  },
  'prayer.invalidIshaInterval': {
    'ar': 'أدخل عددًا صحيحًا من 0 إلى 180.',
    'en': 'Enter a whole number from 0 to 180.',
    'tr': '0 ile 180 arasında bir tam sayı girin.',
  },
  'prayer.invalidOffset': {
    'ar': 'أدخل عددًا صحيحًا من ‎-{max} إلى {max} دقيقة.',
    'en': 'Enter a whole number from -{max} to {max} minutes.',
    'tr': '-{max} ile {max} dakika arasında bir tam sayı girin.',
  },
  'prayer.applyOffset': {'ar': 'تطبيق', 'en': 'Apply', 'tr': 'Uygula'},
  'prayer.setupPermissions': {
    'ar': 'إعداد أذونات الأذان',
    'en': 'Set up adhan permissions',
    'tr': 'Ezan izinlerini ayarla',
  },
  'prayer.permissionSetupHelp': {
    'ar': 'اتّبع خطوات النظام للأذونات المطلوبة على جهازك.',
    'en': 'Follow the system prompts for the permissions your device needs.',
    'tr': 'Cihazınızın gerektirdiği izinler için sistem adımlarını izleyin.',
  },
  'prayer.permissionsReady': {
    'ar': 'أذونات الأذان المطلوبة مفعّلة',
    'en': 'Required adhan permissions are enabled',
    'tr': 'Gerekli ezan izinleri etkin',
  },
  'prayer.permissionSetupError': {
    'ar': 'تعذّر فتح إعدادات الإذن. أعد المحاولة.',
    'en': 'Could not open permission settings. Try again.',
    'tr': 'İzin ayarları açılamadı. Tekrar deneyin.',
  },
  'prayer.stopAdhanOnFlip': {
    'ar': 'إيقاف الأذان عند قلب الهاتف على وجهه',
    'en': 'Stop adhan when the phone is turned face down',
    'tr': 'Telefonu yüzüstü çevirince ezanı durdur',
  },
  'prayer.stopAdhanOnKey': {
    'ar': 'إيقاف الأذان بأزرار الهاتف',
    'en': 'Stop adhan with device buttons',
    'tr': 'Cihaz tuşlarıyla ezanı durdur',
  },
  'prayer.stopAdhanOnKeyHelp': {
    'ar': 'تغيير صوت المنبّه يوقف الأذان. يستمر الأذان عند قفل الشاشة.',
    'en': 'Changing alarm volume stops the adhan. Screen lock keeps it playing.',
    'tr': 'Alarm sesini değiştirmek ezanı durdurur. Ekran kilidinde ezan devam eder.',
  },
  'prayer.qiblaFacing': {
    'ar': 'استقبال القبلة',
    'en': 'Facing the Qibla',
    'tr': 'Kıbleye dönüldü',
  },
  'prayer.qiblaTurnLeft': {
    'ar': 'انعطف يسارًا',
    'en': 'Turn left',
    'tr': 'Sola dönün',
  },
  'prayer.qiblaTurnRight': {
    'ar': 'انعطف يمينًا',
    'en': 'Turn right',
    'tr': 'Sağa dönün',
  },
  'prayer.qiblaTurnSlightlyLeft': {
    'ar': 'انعطف يسارًا قليلًا',
    'en': 'Turn slightly left',
    'tr': 'Hafifçe sola dönün',
  },
  'prayer.qiblaTurnSlightlyRight': {
    'ar': 'انعطف يمينًا قليلًا',
    'en': 'Turn slightly right',
    'tr': 'Hafifçe sağa dönün',
  },
};

String? localInterfaceText(String key, String code) =>
    _localUi[key]?[code] ?? _localUi[key]?['ar'];

final _messageVariable = RegExp(r'\{([a-zA-Z][a-zA-Z0-9_]*)\}');

/// Substitute the template once. Inserted personal text is never interpreted as
/// another placeholder, even when it contains braces or another argument name.
String formatInterfaceMessage(String template, Map<String, Object> args) =>
    westernDigits(template).replaceAllMapped(
      _messageVariable,
      (match) =>
          args.containsKey(match[1]) ? args[match[1]].toString() : match[0]!,
    );

/// A snapshot for background plans. It contains interface text only; recordings,
/// scripture and user-authored text never pass through this registry.
class InterfaceMessages {
  InterfaceMessages(this.code, Map<String, String> values)
    : strings = Map.unmodifiable({
        for (final entry in _localUi.entries)
          entry.key: entry.value[code] ?? entry.value['ar']!,
        ...values,
      });

  factory InterfaceMessages.bundled(String code) => InterfaceMessages(code, {
    for (final entry in _registry.entries)
      entry.key as String: (entry.value[code] ?? entry.value['ar']) as String,
  });

  static final _registry = jsonDecode(bundledUiJson) as Map;
  static final _directions = {
    for (final language in jsonDecode(bundledLanguagesJson) as List)
      language['locale'] as String: language['direction'] as String,
  };
  final String code;
  final Map<String, String> strings;
  LocaleFormats get formats => LocaleFormats(code);

  String text(String key, {Map<String, Object> args = const {}}) {
    final result = strings[key] ?? (_registry[key]?['ar'] as String?) ?? key;
    return formatInterfaceMessage(result, args);
  }

  Map<String, Object> get nativePayload => {
    'locale': code,
    'direction': _directions[code] ?? 'rtl',
    'strings': {
      for (final entry in strings.entries)
        if (entry.key.startsWith('native.'))
          entry.key: westernDigits(entry.value),
    },
  };
}
