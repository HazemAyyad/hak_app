import 'dart:convert';
import 'bundled_localization.dart';
import 'locale_formats.dart';

// Local additions can ship without invalidating previously signed language packs.
const _localUi = <String, Map<String, String>>{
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
    'ar': 'يشمل تغيير مستوى الصوت وقفل الشاشة.',
    'en': 'Includes volume changes and locking the screen.',
    'tr': 'Ses düzeyi değişikliklerini ve ekranı kilitlemeyi kapsar.',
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
