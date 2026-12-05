import 'app_loading.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_appearance.dart';
import 'core/branding/haq_logo.dart';
import 'navigation/app_bottom_navigation.dart';
import 'navigation/app_section.dart';
import 'navigation/settings_header.dart';
import 'features/settings/data/app_settings.dart';
import 'features/settings/data/reminder_controller.dart';
import 'features/settings/presentation/dhikr_sounds_page.dart';
import 'features/prayer/data/prayer_models.dart';
import 'core/localization/app_localization.dart';
import 'core/localization/language_page.dart';
import 'core/localization/ui_text.dart';
import 'core/localization/time_picker_12h.dart';

part 'settings_reminders.dart';
part 'settings_dhikr_picker.dart';

const _teal = Color(0xFF0A8B80);

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    this.onQuranSettings,
    this.onPrayerSettings,
    this.onQuranAccount,
    this.onQuranDownloads,
    this.reminders,
    this.loadReminders,
    this.section = AppSection.more,
    this.onDestinationSelected,
  });
  final VoidCallback? onQuranSettings;
  final VoidCallback? onPrayerSettings;
  final VoidCallback? onQuranAccount, onQuranDownloads;
  final ReminderController? reminders;
  final Future<ReminderController?> Function()? loadReminders;
  final AppSection section;
  final ValueChanged<int>? onDestinationSelected;

  @override
  Widget build(BuildContext context) => _SettingsShell(
    title: 'إعدادات التطبيق',
    icon: Icons.settings_outlined,
    section: section,
    onDestinationSelected: onDestinationSelected,
    child: Column(
      children: [
        _section('الحساب والبيانات'),
        _link(context, SettingKind.account),
        _section('المظهر والقراءة'),
        _link(context, SettingKind.appearance),
        _link(context, SettingKind.quran),
        _section('الصلاة والتذكيرات'),
        _link(context, SettingKind.prayer),
        _link(context, SettingKind.reminders),
        _link(context, SettingKind.notifications),
        _section('إعدادات إضافية'),
        _SettingsTile(
          icon: Icons.language,
          title: context.tr('language.title', fallback: 'لغة التطبيق'),
          subtitle:
              LocalizationScope.maybeOf(context)?.language.name ?? 'العربية',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const LanguagePage())),
        ),
        _link(context, SettingKind.hijri),
        _link(context, SettingKind.storage),
        _link(context, SettingKind.privacy),
        _link(context, SettingKind.about),
      ],
    ),
  );

  Widget _section(String text) => _SectionTitle(text);

  Widget _link(BuildContext context, SettingKind kind) => _SettingsTile(
    icon: kind.icon,
    title: kind.title,
    subtitle: kind.subtitle,
    onTap: () => openSection(context, kind),
  );

  void openSection(
    BuildContext context,
    SettingKind kind, {
    String? reminderGroup,
  }) {
    final openFeature = switch (kind) {
      SettingKind.account => onQuranAccount,
      SettingKind.prayer => onPrayerSettings,
      SettingKind.storage => onQuranDownloads,
      SettingKind.quran => onQuranSettings,
      _ => null,
    };
    if (openFeature != null) {
      openFeature();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: onDestinationSelected == null
            ? null
            : BottomNavigationRouteSettings(name: '/settings/${kind.name}'),
        builder: (_) =>
            reminders == null &&
                loadReminders != null &&
                [
                  SettingKind.reminders,
                  SettingKind.notifications,
                  SettingKind.privacy,
                  SettingKind.hijri,
                ].contains(kind)
            ? _LoadReminderSettings(
                kind: kind,
                load: loadReminders!,
                reminderGroup: reminderGroup,
                section: section,
                onDestinationSelected: onDestinationSelected,
              )
            : SettingsDetailPage(
                kind: kind,
                reminders: reminders,
                reminderGroup: reminderGroup,
                section: section,
                onDestinationSelected: onDestinationSelected,
              ),
      ),
    );
  }
}

enum SettingKind {
  account('حسابي', 'احتفظ بتقدمك وإعداداتك', Icons.person_outline),
  appearance(
    'المظهر وإعدادات العرض',
    'خصص الألوان ونوع الخط وحجمه',
    Icons.palette_outlined,
  ),
  quran(
    'إعدادات القرآن الكريم',
    'القراءة والتلاوة والتفسير',
    Icons.menu_book_outlined,
  ),
  prayer(
    'مواقيت الصلاة والأذان',
    'الموقع والحساب والتنبيهات',
    Icons.access_time,
  ),
  reminders('الأذكار والتذكيرات', 'خصص أوقات الذكر والورد', Icons.eco_outlined),
  notifications(
    'التنبيهات الذكية',
    'الصوت والمظهر وطريقة التفاعل',
    Icons.notifications_none,
  ),
  hijri(
    'التاريخ الهجري',
    'تصحيح اليوم وعرض التاريخ',
    Icons.calendar_month_outlined,
  ),
  storage(
    'التخزين دون إنترنت',
    'إدارة المواد المحملة',
    Icons.download_outlined,
  ),
  privacy(
    'الصلاحيات والخصوصية',
    'موقعك وإشعاراتك وبياناتك',
    Icons.shield_outlined,
  ),
  about('حول تطبيق حق', 'المساعدة والمعلومات الرسمية', Icons.info_outline);

  const SettingKind(this.title, this.subtitle, this.icon);
  final String title;
  final String subtitle;
  final IconData icon;
}

class SettingsDetailPage extends StatefulWidget {
  const SettingsDetailPage({
    required this.kind,
    this.reminders,
    this.reminderGroup,
    this.section = AppSection.more,
    this.onDestinationSelected,
    super.key,
  });
  final SettingKind kind;
  final ReminderController? reminders;
  final String? reminderGroup;
  final AppSection section;
  final ValueChanged<int>? onDestinationSelected;

  @override
  State<SettingsDetailPage> createState() => _SettingsDetailPageState();
}

class _SettingsDetailPageState extends State<SettingsDetailPage> {
  final _reminderAnchor = GlobalKey();
  AppSettings? _standalone;
  BuildContext? _activeDialog;
  String? _owner;
  AppSettings? get _settings => widget.reminders?.settings ?? _standalone;
  int get _hijriOffset => _settings?.number('hijriOffset', 0) ?? 0;
  @override
  void initState() {
    super.initState();
    _owner = widget.reminders?.settings.scope;
    widget.reminders?.addListener(_ownerChanged);
    if (widget.reminderGroup != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _reminderAnchor.currentContext;
        if (target != null) Scrollable.ensureVisible(target, alignment: .15);
      });
    }
    if (widget.reminders == null) {
      SharedPreferences.getInstance().then((prefs) {
        if (mounted) setState(() => _standalone = AppSettings(prefs, 'guest'));
      });
    }
  }

  @override
  void dispose() {
    widget.reminders?.removeListener(_ownerChanged);
    _standalone?.dispose();
    super.dispose();
  }

  void _ownerChanged() {
    final next = widget.reminders?.settings.scope;
    if (next == _owner) return;
    _owner = next;
    final dialog = _activeDialog;
    if (dialog != null &&
        dialog.mounted &&
        ModalRoute.of(dialog)?.isCurrent == true) {
      Navigator.pop(dialog);
    }
    _activeDialog = null;
  }

  bool _value(String key, [bool initial = true]) =>
      _settings?.flag(key) ?? false;

  void _toggle(String key, bool value) => unawaited(_settings!.set(key, value));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.reminders ?? _settings ?? const _EmptySettings(),
    builder: (context, _) => _SettingsShell(
      title: widget.kind.title,
      subtitle: widget.kind.subtitle,
      icon: widget.kind.icon,
      section: widget.section,
      onDestinationSelected: widget.onDestinationSelected,
      child: Column(
        children: [
          if (_settings?.error case final error?)
            _NoticeBox('لم يكتمل الحفظ', error),
          if (_settings == null && widget.kind != SettingKind.appearance)
            const AppLoadingSkeleton(page: false)
          else
            _body(),
        ],
      ),
    ),
  );

  Widget _body() {
    switch (widget.kind) {
      case SettingKind.account:
        return _account();
      case SettingKind.appearance:
        return _appearance();
      case SettingKind.quran:
        return _quran();
      case SettingKind.prayer:
        return _prayer();
      case SettingKind.reminders:
        return _reminderControls();
      case SettingKind.notifications:
        return _notificationControls();
      case SettingKind.hijri:
        return _hijri();
      case SettingKind.storage:
        return _storage();
      case SettingKind.privacy:
        return _permissionControls();
      case SettingKind.about:
        return _about();
    }
  }

  Widget _account() => Column(
    children: [
      _FeatureCard(
        icon: Icons.person_outline,
        title: 'حسابك وبياناتك',
        subtitle: 'تستخدم الجزء الديني حالياً كضيف',
        badge: 'ضيف — حفظ محلي',
      ),
      _SectionTitle('تسجيل الدخول'),
      _PrimaryButton('تسجيل الدخول أو إنشاء حساب', Icons.person_outline),
      _InfoBox(
        'يمكنك الاستمرار كضيف',
        'تبقى أذكارك وإعداداتك وتقدمك محفوظة على هذا الجهاز فقط، دون مزامنة بين الأجهزة.',
      ),
      _SectionTitle('حفظ البيانات والمزامنة'),
      _SettingsTile(
        icon: Icons.sync,
        title: 'مزامنة التقدم والإعدادات',
        subtitle: 'تعمل بعد تسجيل الدخول وربط الحساب',
        value: 'يتطلب حساب',
      ),
      _SettingsTile(
        icon: Icons.storage_outlined,
        title: 'بيانات الضيف المحفوظة',
        subtitle: 'الأذكار والعلامات المرجعية وتقدم القراءة',
        value: 'على هذا الجهاز',
      ),
      _SettingsTile(
        icon: Icons.restore,
        title: 'استعادة البيانات',
        subtitle: 'استرجاع التقدم المتزامن للحساب',
        value: 'تسجيل الدخول',
      ),
      _NoticeBox(
        'نقل بيانات الضيف عند التسجيل',
        'تحدد آلية دمج أو نقل بيانات الضيف إلى الحساب في السياسة التنفيذية قبل البرمجة.',
      ),
    ],
  );

  Widget _appearance() {
    final appearance = AppearanceScope.of(context);
    final palette = AppPalette.of(context);
    final modes = [
      (
        context.settingsLabel('فاتح'),
        ThemeMode.light,
        null,
        Icons.light_mode_outlined,
        const Color(0xFFFFFCF7),
        const Color(0xFF87651F),
      ),
      (
        context.tr('settings.navyMode', fallback: 'كحلي'),
        ThemeMode.dark,
        AppDarkStyle.original,
        Icons.dark_mode_outlined,
        const Color(0xFF132331),
        const Color(0xFF89DAD0),
      ),
      (
        context.tr('settings.blackMode', fallback: 'داكن'),
        ThemeMode.dark,
        AppDarkStyle.black,
        Icons.dark_mode_outlined,
        Colors.black,
        Colors.white,
      ),
      (
        context.settingsLabel('تلقائي'),
        ThemeMode.system,
        null,
        Icons.brightness_auto_outlined,
        palette.neutral,
        palette.tealHeading,
      ),
    ];
    Widget modeButton(int index) {
      final (label, mode, darkStyle, icon, background, foreground) =
          modes[index];
      return Expanded(
        child: _AppearanceModeButton(
          key: ValueKey('app-mode-${darkStyle?.name ?? mode.name}'),
          label: label,
          icon: icon,
          background: background,
          foreground: foreground,
          selected:
              !appearance.timed &&
              appearance.mode == mode &&
              (darkStyle == null || appearance.darkStyle == darkStyle),
          onTap: () => appearance.setMode(mode, darkStyle: darkStyle),
        ),
      );
    }

    return Column(
      children: [
        _SectionTitle('وضع التطبيق'),
        Row(children: [modeButton(0), const SizedBox(width: 6), modeButton(1)]),
        const SizedBox(height: 6),
        Row(children: [modeButton(2), const SizedBox(width: 6), modeButton(3)]),
        const SizedBox(height: 6),
        _SettingsTile(
          icon: Icons.schedule,
          title: 'المظهر حسب الوقت',
          subtitle: 'نهار فاتح وليل داكن حسب وقت الجهاز',
          trailing: Switch(
            value: appearance.timed,
            onChanged: appearance.setTimed,
          ),
        ),
        _Panel(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: ExpansionTile(
            key: const PageStorageKey('appearance-schedule'),
            tilePadding: EdgeInsets.zero,
            minTileHeight: 48,
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text(
              context.settingsLabel('أوقات النهار والليل'),
              style: TextStyle(
                color: palette.tealHeading,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            children: [
              _scheduleTime(appearance, day: true),
              _scheduleTime(appearance, day: false),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  context.settingsLabel(
                    'تتبدل بطاقة أذكار الرئيسية بين الصباح والمساء حسب هذين الوقتين، حتى عند اختيار المظهر يدويًا.',
                  ),
                  style: TextStyle(color: palette.muted, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
        _SectionTitle('لون التطبيق'),
        _Panel(
          padding: const EdgeInsets.all(4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1);
              final columns = (constraints.maxWidth / (64 * textScale))
                  .floor()
                  .clamp(2, 5);
              return Wrap(
                children: [
                  for (final color in AppColor.values)
                    SizedBox(
                      width: (constraints.maxWidth / columns).floorToDouble(),
                      child: Semantics(
                        selected: appearance.color == color,
                        child: TextButton(
                          key: ValueKey('app-color-${color.name}'),
                          onPressed: () => appearance.setColor(color),
                          style: TextButton.styleFrom(
                            foregroundColor: palette.heading,
                            backgroundColor: appearance.color == color
                                ? palette.paleTeal
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 11,
                                backgroundColor: color.seed,
                                child: appearance.color == color
                                    ? const Icon(
                                        Icons.check,
                                        size: 15,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                context.settingsLabel(color.label),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        _SectionTitle('خط التطبيق'),
        _Panel(
          child: DropdownButtonFormField<AppFont>(
            key: ValueKey('app-font-${appearance.font.name}'),
            initialValue: appearance.font,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (value) {
              if (value != null) appearance.setFont(value);
            },
            items: [
              for (final font in AppFont.values)
                DropdownMenuItem(
                  value: font,
                  child: Text(
                    context.settingsLabel(font.label),
                    style: TextStyle(fontFamily: font.family),
                  ),
                ),
            ],
          ),
        ),
        _SectionTitle('حجم الخط'),
        _Panel(
          child: Column(
            children: [
              Slider(
                value: appearance.fontScale,
                min: .85,
                max: 1.2,
                onChanged: appearance.setFontScale,
                activeColor: palette.tealHeading,
                semanticFormatterCallback: (value) =>
                    '${(value * 100).round()}%',
              ),
              Row(
                children: [
                  for (final (label, size) in [
                    ('صغير', .85),
                    ('متوسط', 1.0),
                    ('كبير', 1.2),
                  ])
                    Expanded(
                      child: TextButton(
                        onPressed: () => appearance.setFontScale(size),
                        child: Text(
                          context.settingsLabel(label),
                          style: TextStyle(
                            fontWeight:
                                (appearance.fontScale - size).abs() < .04
                                ? FontWeight.w900
                                : FontWeight.w400,
                            color: palette.tealHeading,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Divider(height: 12, color: palette.border),
              Text(
                '﴿ أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ ﴾',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, color: palette.tealHeading),
              ),
              Text(
                context.settingsLabel('سورة الرعد — الآية 28 (مقتطف)'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: palette.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _scheduleTime(AppAppearance appearance, {required bool day}) {
    final minute = day ? appearance.dayStart : appearance.nightStart;
    return _SettingsTile(
      icon: day ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
      title: day ? 'بداية النهار' : 'بداية الليل',
      value: AppSettings.clockLabel(
        minute,
        am: context.tr('time.am'),
        pm: context.tr('time.pm'),
      ),
      onTap: () async {
        final time = await showTimePicker12h(
          context: context,
          initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
        );
        if (!mounted || time == null) return;
        final value = time.hour * 60 + time.minute;
        if (value == (day ? appearance.nightStart : appearance.dayStart)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.settingsLabel('اختر وقتين مختلفين للنهار والليل'),
              ),
            ),
          );
          return;
        }
        await appearance.setSchedule(
          day: day ? value : appearance.dayStart,
          night: day ? appearance.nightStart : value,
        );
      },
    );
  }

  Widget _quran() => const _InfoBox(
    'إعدادات القرآن الكريم',
    'افتح إعدادات القرآن من القائمة الرئيسية للإعدادات؛ تُستخدم إعدادات القارئ الأصلية دون نسخة مكررة.',
  );

  Widget _prayer() => const _NoticeBox(
    'مواقيت الصلاة',
    'لم يُحدد موقع أو أسلوب حساب بعد. سيُربط هذا القسم بالمواقيت في مرحلة الصلاة والقبلة؛ لا تُجدول تنبيهات من مواقيت افتراضية.',
  );
  Widget _storage() => Column(
    children: [
      _SectionTitle('مساحة المحتوى'),
      _Panel(
        child: Column(
          children: [
            _PanelHeading(
              'المحتوى المحفوظ على الجهاز',
              'مثال توضيحي — الأرقام الفعلية من الجهاز',
            ),
            SizedBox(height: 22),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                value: .52,
                minHeight: 12,
                backgroundColor: Color(0xFFE4E6E3),
                color: appAccent(context, _teal),
              ),
            ),
            SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              runSpacing: 8,
              children: [
                Text(
                  context.settingsLabel('• التلاوات والقرآن'),
                  style: TextStyle(color: AppPalette.of(context).tealHeading),
                ),
                Text(
                  context.settingsLabel('• الأذكار والملفات'),
                  style: TextStyle(color: AppPalette.of(context).gold),
                ),
              ],
            ),
          ],
        ),
      ),
      _SectionTitle('الملفات المحفوظة'),
      _SettingsTile(
        icon: Icons.headphones_outlined,
        title: 'إدارة التلاوات الصوتية',
        subtitle: 'تصفح أو حذف الملفات المحملة',
        value: 'فتح',
      ),
      _SettingsTile(
        icon: Icons.menu_book_outlined,
        title: 'المحتوى الديني المحلي',
        subtitle: 'الآيات والأذكار المتاحة دون إنترنت',
        value: 'عرض',
      ),
      _SettingsTile(
        icon: Icons.download_outlined,
        title: 'تنزيلات قيد الانتظار',
        subtitle: 'المتابعة أو إعادة المحاولة',
        value: 'إدارة',
      ),
      _SectionTitle('التحكم في التخزين'),
      _SettingsTile(
        icon: Icons.delete_outline,
        title: 'حذف ما تم تحميله',
        subtitle: 'الحذف بعد تأكيد المستخدم',
        value: 'اختيار الملفات',
      ),
      _InfoBox(
        'المزامنة والتنزيل',
        'يبقى المحتوى المحمل متاحاً دون اتصال حينما تسمح خصائصه ومصادره.',
      ),
    ],
  );

  Widget _hijri() => Column(
    children: [
      _SectionTitle('التاريخ المعروض'),
      _Panel(
        child: Column(
          children: [
            Text(
              context.settingsLabel('التاريخ الهجري الحالي'),
              style: TextStyle(color: AppPalette.of(context).muted),
            ),
            SizedBox(height: 18),
            Text(
              widget.reminders?.prayer?.hijriLabel ??
                  prayerHijriDate(
                    DateTime.now(),
                    correction: _settings!.flag('correctHijri')
                        ? _hijriOffset
                        : 0,
                  ),
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w900,
                color: AppPalette.of(context).tealHeading,
              ),
            ),
            SizedBox(height: 18),
            Text(
              context.settingsLabel('يمكن تصحيح اليوم يدوياً عند الحاجة'),
              style: TextStyle(color: AppPalette.of(context).muted),
            ),
          ],
        ),
      ),
      _SectionTitle('تصحيح التاريخ الهجري'),
      _Panel(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _CircleAction(
                  Icons.remove,
                  () => _settings!.set(
                    'hijriOffset',
                    (_hijriOffset - 1).clamp(-3, 3),
                  ),
                ),
                Column(
                  children: [
                    Text(
                      '$_hijriOffset',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        color: AppPalette.of(context).tealHeading,
                      ),
                    ),
                    Text(
                      context.settingsLabel('يوم'),
                      style: TextStyle(color: AppPalette.of(context).muted),
                    ),
                  ],
                ),
                _CircleAction(
                  Icons.add,
                  () => _settings!.set(
                    'hijriOffset',
                    (_hijriOffset + 1).clamp(-3, 3),
                  ),
                ),
              ],
            ),
            SizedBox(height: 20),
            Text(
              context.settingsLabel('مقدار الإزاحة عن التاريخ المحسوب'),
              style: TextStyle(color: AppPalette.of(context).muted),
            ),
          ],
        ),
      ),
      _SettingsTile(
        icon: Icons.refresh,
        title: 'إعادة القيمة الافتراضية',
        subtitle: 'إزالة التصحيح اليدوي',
        value: context.settingsLabel('إعادة الضبط'),
        onTap: () => _settings!.set('hijriOffset', 0),
      ),
      _SectionTitle('تطبيق التصحيح'),
      _switchTile(
        'correctHijri',
        'استخدام التاريخ المصحح',
        'في التاريخ الهجري المعروض داخل التطبيق',
        Icons.calendar_month_outlined,
      ),
      const _InfoBox(
        'الحفظ تلقائي',
        'يُحفظ التصحيح بين -3 و+3 أيام فور تغييره ويُطبق على عرض التقويم. تقويم أم القرى قد يختلف عن إعلان بداية الشهر محلياً؛ لا يغيّر حساب الصلاة أو تاريخ الجهاز.',
      ),
      _NoticeBox(
        'تنبيه',
        'هذا التعديل يغيّر العرض الهجري داخل التطبيق، ولا يغيّر تاريخ الهاتف نفسه.',
      ),
    ],
  );

  Widget _about() => Column(
    children: [
      _FeatureCard(
        icon: Icons.image_outlined,
        title: 'تطبيق حق',
        subtitle: 'المحتوى الديني والخدمات المرتبطة بجمعية حق',
        badge: 'الإصدار: يُعرض من التطبيق',
        showLogo: true,
      ),
      _SectionTitle('المعلومات الرسمية'),
      _SettingsTile(
        icon: Icons.info_outline,
        title: 'عن جمعية حق',
        subtitle: 'معلومات الجمعية ورسالتها',
        value: 'فتح',
      ),
      _SettingsTile(
        icon: Icons.menu_book_outlined,
        title: 'الشروط والأحكام',
        subtitle: 'المستند القانوني المعتمد',
        value: 'عرض',
      ),
      _SettingsTile(
        icon: Icons.shield_outlined,
        title: 'سياسة الخصوصية',
        subtitle: 'بيانات المستخدم وحقوقه',
        value: 'عرض',
      ),
      _SectionTitle('المساعدة والتواصل'),
      _SettingsTile(
        icon: Icons.help_outline,
        title: 'الأسئلة الشائعة',
        subtitle: 'إجابات عن الاستخدام والتذكيرات',
        value: 'فتح',
      ),
      _SettingsTile(
        icon: Icons.headset_mic_outlined,
        title: 'التواصل مع الدعم',
        subtitle: 'قنوات التواصل التي تعتمدها الجمعية',
        value: 'فتح',
      ),
      _SettingsTile(
        icon: Icons.edit_outlined,
        title: 'إرسال ملاحظة',
        subtitle: 'اقتراح أو مشكلة في التطبيق',
        value: 'فتح',
      ),
    ],
  );

  Widget _switchTile(
    String key,
    String title,
    String subtitle,
    IconData icon, [
    bool initial = true,
  ]) => _SettingsTile(
    icon: icon,
    title: title,
    subtitle: subtitle,
    trailing: Switch(
      value: _value(key, initial),
      onChanged: (v) => _toggle(key, v),
      activeTrackColor: appAccent(context, _teal),
    ),
  );
}

class _SettingsShell extends StatelessWidget {
  const _SettingsShell({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.section = AppSection.more,
    this.onDestinationSelected,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget child;
  final AppSection section;
  final ValueChanged<int>? onDestinationSelected;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppPalette.of(context).background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SettingsHeader(
            title: context.settingsLabel(title),
            subtitle: subtitle == null
                ? null
                : context.settingsLabel(subtitle!),
            icon: icon,
          ),
          SafeArea(
            top: false,
            bottom: onDestinationSelected == null,
            minimum: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: child,
          ),
        ],
      ),
      bottomNavigationBar: onDestinationSelected == null
          ? null
          : AppBottomNavigation(
              section: section,
              onSelected: onDestinationSelected!,
            ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(3, 8, 3, 5),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        context.settingsLabel(text),
        style: TextStyle(
          color: AppPalette.of(context).gold,
          fontSize: 14,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.value,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final showValueBelow =
        context.dependOnInheritedWidgetOfExactType<_CompactSmartSettings>() !=
        null;
    const radius = BorderRadius.all(Radius.circular(12));
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: palette.border),
          borderRadius: radius,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: subtitle.isEmpty ? 48 : 55),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.paleTeal,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: SizedBox.square(
                      dimension: 32,
                      child: Icon(icon, color: palette.tealHeading, size: 19),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.settingsLabel(title),
                          style: TextStyle(
                            color: palette.tealHeading,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            context.settingsLabel(subtitle),
                            style: TextStyle(
                              color: palette.muted,
                              fontSize: 11.5,
                              height: 1.25,
                            ),
                          ),
                        if (showValueBelow && value != null)
                          Text(
                            context.settingsLabel(value!),
                            style: TextStyle(color: palette.gold, fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null)
                    trailing!
                  else ...[
                    if (!showValueBelow && value != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          context.settingsLabel(value!),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: palette.heading,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? Icons.chevron_left
                            : Icons.chevron_right,
                        textDirection: TextDirection.ltr,
                        color: palette.tealHeading,
                        size: 18,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactSmartSettings extends InheritedWidget {
  const _CompactSmartSettings({required super.child});

  @override
  bool updateShouldNotify(_CompactSmartSettings oldWidget) => false;
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(10)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 5),
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _PanelHeading extends StatelessWidget {
  const _PanelHeading(this.title, this.subtitle);
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          context.settingsLabel(title),
          style: TextStyle(
            color: AppPalette.of(context).tealHeading,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      Flexible(
        child: Text(
          context.settingsLabel(subtitle),
          style: TextStyle(color: AppPalette.of(context).muted, fontSize: 11),
        ),
      ),
    ],
  );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    this.showLogo = false,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final bool showLogo;
  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      children: [
        showLogo
            ? Image.asset(
                haqLogoAsset(darkBackground: AppPalette.of(context).dark),
                width: 100,
                height: 100,
              )
            : Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: AppPalette.of(context).paleTeal,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: appAccent(context, _teal), size: 45),
              ),
        SizedBox(height: 10),
        Text(
          context.settingsLabel(title),
          style: TextStyle(
            color: AppPalette.of(context).tealHeading,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(height: 9),
        Text(
          context.settingsLabel(subtitle),
          textAlign: TextAlign.center,
          style: TextStyle(color: AppPalette.of(context).muted),
        ),
        SizedBox(height: 9),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppPalette.of(context).notice,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            context.settingsLabel(badge),
            style: TextStyle(color: AppPalette.of(context).gold),
          ),
        ),
      ],
    ),
  );
}

class _AppearanceModeButton extends StatelessWidget {
  const _AppearanceModeButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.heading,
          backgroundColor: selected ? palette.paleTeal : palette.surface,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          side: BorderSide(
            color: selected ? palette.tealHeading : palette.border,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                border: Border.all(color: palette.border),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SizedBox.square(
                dimension: 28,
                child: Icon(icon, color: foreground, size: 17),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (selected)
              Icon(Icons.check_circle, size: 15, color: palette.tealHeading),
          ],
        ),
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox(this.title, this.text);
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 5),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppPalette.of(context).paleTeal,
      borderRadius: BorderRadius.circular(17),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.settingsLabel(title),
          style: TextStyle(
            color: AppPalette.of(context).tealHeading,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(height: 5),
        Text(
          context.settingsLabel(text),
          style: TextStyle(
            color: AppPalette.of(context).muted,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      ],
    ),
  );
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox(this.title, this.text);
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 5),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppPalette.of(context).notice,
      borderRadius: BorderRadius.circular(17),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.settingsLabel(title),
          style: TextStyle(
            color: AppPalette.of(context).gold,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(height: 5),
        Text(
          context.settingsLabel(text),
          style: TextStyle(
            color: AppPalette.of(context).muted,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      ],
    ),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton(this.text, this.icon);
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: 8),
    child: SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton.icon(
        onPressed: () {},
        icon: Icon(icon),
        label: Text(
          context.settingsLabel(text),
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: appAccentFill(context, const Color(0xFF075C57)),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    ),
  );
}

class _CircleAction extends StatelessWidget {
  const _CircleAction(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap,
    icon: Icon(icon),
    color: appAccent(context, _teal),
    style: IconButton.styleFrom(
      backgroundColor: AppPalette.of(context).paleTeal,
      fixedSize: Size(58, 58),
    ),
  );
}
