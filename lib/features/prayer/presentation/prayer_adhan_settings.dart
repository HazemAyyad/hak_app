part of 'prayer_page.dart';

/// The single entry for prayer alerts, shared by Home, Qibla and Settings.
class PrayerAdhanSettingsPage extends StatefulWidget {
  const PrayerAdhanSettingsPage({
    super.key,
    required this.controller,
    this.beforeAudio,
    this.enableReminders,
    this.onOpenRoute,
  });
  final ValueChanged<String>? onOpenRoute;
  final PrayerController controller;
  final Future<void> Function()? beforeAudio;
  final Future<bool> Function()? enableReminders;
  @override
  State<PrayerAdhanSettingsPage> createState() =>
      _PrayerAdhanSettingsPageState();
}

class _PrayerAdhanSettingsPageState extends State<PrayerAdhanSettingsPage>
    with WidgetsBindingObserver {
  Map<String, dynamic> device = {};
  bool busy = false;
  int? volumeDraft;
  final _locationForm = GlobalKey();
  String? volumeOwner;
  PrayerController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_status());
  }

  Future<void> _status() async {
    try {
      final status = await AdhanLibrary.bridge.invokeMapMethod<String, dynamic>(
        'status',
      );
      final alarm = await AdhanLibrary.bridge.invokeMapMethod<String, dynamic>(
        'adhanStatus',
      );
      if (mounted) setState(() => device = {...?status, ...?alarm});
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_status());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _save(PrayerConfig next) async {
    if (busy) return;
    final owner = c.scope;
    setState(() => busy = true);
    try {
      if (next.notifications &&
          widget.enableReminders != null &&
          !await widget.enableReminders!()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.prayerLabel('تعذّر تفعيل التذكيرات؛ أعد المحاولة'),
              ),
            ),
          );
        }
        return;
      }
      if (c.scope == owner) await c.save(next);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool get _notificationPermission =>
      (device['adhanAllowed'] ?? device['allowed']) == true;

  Future<void> _saveOngoing({bool? enabled, bool? countdown}) async {
    if (busy) return;
    final owner = c.scope;
    setState(() => busy = true);
    try {
      if (enabled != null || countdown != null) {
        if (!await c.save(
          c.config.copyWith(
            ongoingNotification: enabled,
            ongoingCountdown: countdown,
          ),
        )) {
          return;
        }
      }
      final requestPermission =
          enabled == true || (enabled == null && countdown == null);
      if (!mounted || c.scope != owner || !requestPermission) return;
      if (!_notificationPermission || device['nextPrayerAllowed'] == false) {
        await AdhanLibrary.bridge.invokeMethod<void>(
          'requestAdhanPermission',
          _notificationPermission ? 'nextPrayer' : 'notifications',
        );
        await _status();
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('prayer.permissionSetupError'))),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool _permissionMissing(PrayerConfig config) =>
      !_notificationPermission ||
      (device['platform'] == 'android' &&
          (device['exact'] != true ||
              (config.showAdhanScreen && device['fullScreen'] != true)));

  Future<void> _setupPermissions() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final android = device['platform'] == 'android';
      final steps = {
        'notifications': 'allowed',
        if (android) 'exact': 'exact',
        if (android && c.config.showAdhanScreen) 'fullScreen': 'fullScreen',
      };
      for (final step in steps.entries) {
        if (!mounted) return;
        bool granted() => step.key == 'notifications'
            ? _notificationPermission
            : device[step.value] == true;
        if (granted()) continue;
        await AdhanLibrary.bridge.invokeMethod<void>(
          'requestAdhanPermission',
          step.key,
        );
        if (!mounted) return;
        await _status();
        if (!granted()) break;
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('prayer.permissionSetupError'))),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _testPrayer(String kind) async {
    if (busy || !kDebugMode) return;
    final owner = c.scope;
    setState(() => busy = true);
    AdhanLibrary? library;
    try {
      await widget.beforeAudio?.call();
      final voice = c.config.alert(PrayerName.dhuhr).voice;
      if (kind == 'adhan' &&
          !(device['preparedVoices'] as List? ?? []).contains(voice)) {
        library = AdhanLibrary();
        await library.initialize();
        final choice = adhanVoiceById(voice)!;
        final ready = library.downloaded.contains(voice)
            ? await library.prepareVoice(voice)
            : await library.download(choice);
        if (!ready) throw StateError('audio');
      }
      if (!mounted || owner != c.scope) return;
      await AdhanLibrary.bridge.invokeMethod<Object>('schedulePrayerTest', {
        'kind': kind,
        'voice': voice,
        'variant': c.reminderVariant,
        'stopAdhanOnFlip': c.config.stopAdhanOnFlip,
        'stopAdhanOnKey': c.config.stopAdhanOnKey,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.prayerLabel(
                'سيبدأ اختبار الظهر بعد 10 ثوانٍ؛ يمكنك تصغير التطبيق أو قفل الشاشة',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.prayerLabel(
                'تعذّر تجهيز الاختبار؛ تحقق من أذونات الإشعار والتنبيه الدقيق والصوت المحفوظ',
              ),
            ),
          ),
        );
      }
    } finally {
      library?.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editor({
    PrayerName prayer = PrayerName.fajr,
    bool general = false,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PrayerAlertPage(
          controller: c,
          prayer: prayer,
          general: general,
          beforeAudio: widget.beforeAudio,
          enableReminders: widget.enableReminders,
        ),
      ),
    );
    await _status();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppPalette.of(context).background,
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final config = c.config, p = AppPalette.of(context);
          final voice = adhanVoiceById(config.defaultAlert.voice)!;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              SettingsHeader(
                title: context.prayerLabel('إعدادات الأذان'),
                subtitle: context.prayerLabel(
                  'مؤذّنك وتنبيهات صلواتك في مكان واحد',
                ),
                icon: Icons.notifications_outlined,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                child: Column(
                  children: [
                    if (c.error case final error?) _notice(context, error),
                    _panel(
                      context,
                      Column(
                        children: [
                          SwitchListTile(
                            key: const ValueKey('adhan-master'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              context.prayerLabel('تفعيل تنبيهات الصلاة'),
                            ),
                            value: config.notifications,
                            onChanged: busy
                                ? null
                                : (v) =>
                                      _save(config.copyWith(notifications: v)),
                          ),
                          if (device.isNotEmpty && _permissionMissing(config))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.notifications_active_outlined,
                              ),
                              title: Text(
                                context.tr('prayer.setupPermissions'),
                              ),
                              subtitle: Text(
                                context.tr('prayer.permissionSetupHelp'),
                              ),
                              onTap: busy ? null : _setupPermissions,
                            )
                          else if (device.isNotEmpty)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.check_circle_outline),
                              title: Text(
                                context.tr('prayer.permissionsReady'),
                              ),
                            ),
                          if ([
                            'xiaomi',
                            'redmi',
                            'poco',
                          ].contains(device['vendor']))
                            ListTile(
                              key: const ValueKey('adhan-autostart-settings'),
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.restart_alt),
                              title: Text(
                                context.tr('prayer.backgroundAutostart'),
                              ),
                              subtitle: Text(
                                context.tr('prayer.backgroundAutostartHelp'),
                              ),
                              onTap: busy
                                  ? null
                                  : () async {
                                      try {
                                        await AdhanLibrary.bridge
                                            .invokeMethod<void>(
                                              'autoStartSettings',
                                            );
                                      } on PlatformException {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              context.tr(
                                                'prayer.permissionSetupError',
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    },
                            ),
                          if (device['platform'] == 'android')
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.battery_saver_outlined),
                              title: Text(
                                context.tr('prayer.backgroundBattery'),
                              ),
                              subtitle: Text(
                                context.tr('prayer.backgroundBatteryHelp'),
                              ),
                              onTap: () => AdhanLibrary.bridge
                                  .invokeMethod<void>('batterySettings'),
                            ),
                          if (kDebugMode && device['platform'] == 'android')
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                OutlinedButton(
                                  key: const ValueKey('test-dhuhr-reminder'),
                                  onPressed: busy
                                      ? null
                                      : () => _testPrayer('reminderVoice'),
                                  child: Text(
                                    context.prayerLabel(
                                      'اختبار تذكير الظهر (10ث)',
                                    ),
                                  ),
                                ),
                                OutlinedButton(
                                  key: const ValueKey('test-dhuhr-adhan'),
                                  onPressed: busy
                                      ? null
                                      : () => _testPrayer('adhan'),
                                  child: Text(
                                    context.prayerLabel(
                                      'اختبار أذان الظهر (10ث)',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ListTile(
                            title: Text(context.tr('prayer.chooseAdhanForAll')),
                            subtitle: Text(
                              '${voice.displayLabel(context)} • ${config.defaultAlert.mode.displayLabel(context)}',
                            ),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => _editor(general: true),
                          ),
                          Text(
                            context.prayerLabel(
                              'الاختيار العام يطبق على الصلوات الخمس؛ يمكنك تخصيص أي صلاة من القائمة أدناه.',
                            ),
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    if (device['platform'] == 'android' ||
                        (!kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.android))
                      _panel(
                        context,
                        Column(
                          children: [
                            SwitchListTile(
                              key: const ValueKey(
                                'ongoing-prayer-notification',
                              ),
                              contentPadding: EdgeInsets.zero,
                              title: Text(context.tr('prayer.ongoing.title')),
                              subtitle: Text(
                                context.tr('prayer.ongoing.description'),
                              ),
                              value: config.ongoingNotification,
                              onChanged: busy
                                  ? null
                                  : (v) => _saveOngoing(enabled: v),
                            ),
                            if (config.ongoingNotification) ...[
                              SwitchListTile(
                                key: const ValueKey('ongoing-prayer-countdown'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  context.tr('prayer.ongoing.countdown'),
                                ),
                                value: config.ongoingCountdown,
                                onChanged: busy
                                    ? null
                                    : (v) => _saveOngoing(countdown: v),
                              ),
                              if (device.isNotEmpty &&
                                  (!_notificationPermission ||
                                      device['nextPrayerAllowed'] == false))
                                OutlinedButton(
                                  onPressed: busy ? null : () => _saveOngoing(),
                                  child: Text(
                                    context.tr('prayer.ongoing.permission'),
                                  ),
                                ),
                              if (config.location == null)
                                TextButton.icon(
                                  onPressed: _openPrayerSettings,
                                  icon: const Icon(Icons.location_on_outlined),
                                  label: Text(
                                    context.tr('prayer.ongoing.location'),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    _panel(
                      context,
                      Column(
                        children: [
                          Text(
                            context.tr(
                              'prayer.volume',
                              args: {
                                'volume': volumeDraft ?? config.adhanVolume,
                              },
                            ),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: p.heading,
                            ),
                          ),
                          Slider(
                            key: const ValueKey('adhan-volume'),
                            min: 0,
                            max: 100,
                            divisions: 10,
                            value: (volumeDraft ?? config.adhanVolume)
                                .toDouble(),
                            label: '${volumeDraft ?? config.adhanVolume}٪',
                            onChangeStart: (_) => volumeOwner = c.scope,
                            onChanged: busy
                                ? null
                                : (v) =>
                                      setState(() => volumeDraft = v.round()),
                            onChangeEnd: (v) async {
                              if (volumeOwner != c.scope) {
                                setState(() => volumeDraft = null);
                                return;
                              }
                              await _save(
                                config.copyWith(adhanVolume: v.round()),
                              );
                              if (mounted) setState(() => volumeDraft = null);
                            },
                          ),
                          Text(
                            context.prayerLabel(
                              'على Android يُرفع صوت المنبّه وقت الأذان للمستوى المختار ثم يعود كما كان. قيود النظام وعدم الإزعاج تبقى فعّالة.',
                            ),
                            style: TextStyle(fontSize: 12),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              context.prayerLabel('شاشة الأذان الكاملة'),
                            ),
                            subtitle: Text(
                              device['platform'] == 'ios'
                                  ? context.prayerLabel(
                                      'على iPhone يظهر إشعار بصوت قصير حسب قيود النظام',
                                    )
                                  : context.prayerLabel(
                                      'بدل الاكتفاء بالإشعار، عندما يسمح الجهاز',
                                    ),
                            ),
                            value: config.showAdhanScreen,
                            onChanged: busy || device['platform'] == 'ios'
                                ? null
                                : (v) => _save(
                                    config.copyWith(showAdhanScreen: v),
                                  ),
                          ),
                          if (device['platform'] == 'android') ...[
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(context.tr('prayer.stopAdhanOnFlip')),
                              value: config.stopAdhanOnFlip,
                              onChanged: busy
                                  ? null
                                  : (value) => _save(
                                      config.copyWith(stopAdhanOnFlip: value),
                                    ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(context.tr('prayer.stopAdhanOnKey')),
                              subtitle: Text(
                                context.tr('prayer.stopAdhanOnKeyHelp'),
                              ),
                              value: config.stopAdhanOnKey,
                              onChanged: busy
                                  ? null
                                  : (value) => _save(
                                      config.copyWith(stopAdhanOnKey: value),
                                    ),
                            ),
                          ],
                          if ([
                            'xiaomi',
                            'redmi',
                            'poco',
                          ].contains(device['vendor']))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.phonelink_lock_outlined,
                              ),
                              title: Text(
                                context.prayerLabel(
                                  'إدارة أذونات شاشة القفل على Xiaomi',
                                ),
                              ),
                              subtitle: Text(
                                context.prayerLabel(
                                  'فعّل Show on Lock screen وفتح النوافذ أثناء العمل بالخلفية لظهور شاشة الأذان',
                                ),
                              ),
                              onTap: () => AdhanLibrary.bridge
                                  .invokeMethod<void>('vendorAlarmPermissions'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final route = await Navigator.push<String>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      AdhanScreenPreview(controller: c),
                                ),
                              );
                              if (!context.mounted ||
                                  route == null ||
                                  route == 'prayer-settings') {
                                return;
                              }
                              if (widget.onOpenRoute != null) {
                                Navigator.pop(context);
                                widget.onOpenRoute!(route);
                              }
                            },
                            icon: const Icon(Icons.preview_outlined),
                            label: Text(
                              context.prayerLabel('معاينة شاشة الأذان'),
                            ),
                          ),
                          DropdownButtonFormField<int>(
                            key: ValueKey('iqama-${config.iqamaMinutes}'),
                            initialValue: config.iqamaMinutes,
                            decoration: InputDecoration(
                              labelText: context.prayerLabel(
                                'عدّ الإقامة بعد الأذان',
                              ),
                            ),
                            items: [
                              for (final n in {
                                0,
                                5,
                                10,
                                15,
                                20,
                                25,
                                30,
                                45,
                                60,
                                config.iqamaMinutes,
                              }.toList()..sort())
                                DropdownMenuItem(
                                  value: n,
                                  child: Text(
                                    n == 0
                                        ? context.prayerLabel('إخفاء العدّ')
                                        : context.tr(
                                            'prayer.minutes',
                                            args: {'count': n},
                                          ),
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    if (v != null) {
                                      _save(config.copyWith(iqamaMinutes: v));
                                    }
                                  },
                          ),
                          Text(
                            context.prayerLabel(
                              'مدة الإقامة اختيارك الشخصي، وليست موعدًا رسميًا للمسجد.',
                            ),
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    _panel(
                      context,
                      Column(
                        children: [
                          ListTile(
                            title: Text(
                              context.prayerLabel(
                                'الصلوات التي يصدر لها تنبيه',
                              ),
                            ),
                          ),
                          for (final prayer in PrayerName.values.where(
                            (p) => p != PrayerName.sunrise,
                          )) ...[
                            SwitchListTile(
                              key: ValueKey('adhan-enabled-${prayer.name}'),
                              contentPadding: EdgeInsets.zero,
                              title: Text(prayer.displayLabel(context)),
                              value: config.enabledPrayers.contains(
                                prayer.name,
                              ),
                              subtitle: Text(
                                '${config.alert(prayer).mode.displayLabel(context)} • ${adhanVoiceById(config.alert(prayer).voice)!.displayLabel(context)}',
                              ),
                              secondary: IconButton(
                                tooltip: context.tr(
                                  'prayer.customize',
                                  args: {
                                    'prayer': prayer.displayLabel(context),
                                  },
                                ),
                                icon: const Icon(Icons.tune),
                                onPressed: () => _editor(prayer: prayer),
                              ),
                              onChanged: busy
                                  ? null
                                  : (v) {
                                      final selection = config.enabledPrayers
                                          .toSet();
                                      v
                                          ? selection.add(prayer.name)
                                          : selection.remove(prayer.name);
                                      _save(
                                        config.copyWith(
                                          enabledPrayers: selection.toList(),
                                        ),
                                      );
                                    },
                            ),
                            if (prayer == PrayerName.dhuhr)
                              SwitchListTile(
                                key: const ValueKey('adhan-enabled-friday'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(context.prayerLabel('الجمعة')),
                                subtitle: Text(
                                  context.prayerLabel(
                                    'في موعد الظهر يوم الجمعة، بنفس المؤذن ونوع التنبيه',
                                  ),
                                ),
                                value: config.fridayActive,
                                onChanged: busy
                                    ? null
                                    : (value) => _save(
                                        config.copyWith(fridayEnabled: value),
                                      ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    _panel(
                      context,
                      Column(
                        children: [
                          DropdownButtonFormField<int>(
                            key: ValueKey('before-${config.beforeMinutes}'),
                            initialValue: config.beforeMinutes,
                            decoration: InputDecoration(
                              labelText: context.prayerLabel(
                                'التذكير قبل الصلاة',
                              ),
                            ),
                            items: [
                              for (final n in {
                                0,
                                5,
                                10,
                                15,
                                20,
                                30,
                                45,
                                60,
                                config.beforeMinutes,
                              }.toList()..sort())
                                DropdownMenuItem(
                                  value: n,
                                  child: Text(
                                    n == 0
                                        ? context.prayerLabel('بدون تذكير مسبق')
                                        : context.tr(
                                            'prayer.minutes',
                                            args: {'count': n},
                                          ),
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    if (v != null) {
                                      _save(config.copyWith(beforeMinutes: v));
                                    }
                                  },
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.prayerLabel(
                              'التذكير الصوتي: «اقتربت صلاة الفجر/الظهر/العصر/المغرب/العشاء».',
                            ),
                          ),
                          Text(
                            context.prayerLabel(
                              'ثلاث لهجات عربية وصوت إنجليزي مضمّنة، ويمكن إضافة تسجيلك.',
                            ),
                            style: TextStyle(fontSize: 12),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => PrayerReminderRecordingsPage(
                                  controller: c,
                                  beforeAudio: widget.beforeAudio,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.record_voice_over),
                            label: Text(
                              context.prayerLabel('أصوات التذكير قبل الصلاة'),
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            key: ValueKey('after-${config.afterMinutes}'),
                            initialValue: config.afterMinutes,
                            decoration: InputDecoration(
                              labelText: context.prayerLabel(
                                'أذكار بعد الصلاة',
                              ),
                            ),
                            items: [
                              for (final n in {
                                0,
                                1,
                                5,
                                10,
                                15,
                                20,
                                30,
                                config.afterMinutes,
                              }.toList()..sort())
                                DropdownMenuItem(
                                  value: n,
                                  child: Text(
                                    n == 0
                                        ? context.prayerLabel('غير مفعّل')
                                        : context.tr(
                                            'prayer.afterMinutes',
                                            args: {'count': n},
                                          ),
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    if (v != null) {
                                      _save(config.copyWith(afterMinutes: v));
                                    }
                                  },
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'الموقع وحساب المواقيت',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    KeyedSubtree(
                      key: _locationForm,
                      child: PrayerSettingsPage(controller: c, embedded: true),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  void _openPrayerSettings() {
    final formContext = _locationForm.currentContext;
    if (formContext != null) {
      unawaited(
        Scrollable.ensureVisible(
          formContext,
          alignment: 0,
          duration: const Duration(milliseconds: 300),
        ),
      );
    }
  }
}
