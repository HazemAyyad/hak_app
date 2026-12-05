part of 'adhkar_host.dart';

Future<void> openAdhkarDisplaySettings(
  BuildContext context,
  ReligiousController religious,
) async {
  final quran = religious.quran;
  String currentScope() =>
      religiousActivityScope(quran.account.profile?['id'].toString());
  final preferences = quran.preferences;
  if (preferences == null) return;
  final scope = currentScope();
  final settings = AdhkarPreferences.load(preferences, scope);
  await _showAdhkarDisplaySettings(
    context,
    settings: settings,
    title: context.tr('adhkar.settings'),
    useRootNavigator: true,
    volumeSupported: AdhkarVolumeControls().supported,
    onSave: () async {
      if (currentScope() == scope) await settings.save(preferences, scope);
    },
  );
}

enum _AdhkarSettingsAction { smart, display, reminders }

Future<_AdhkarSettingsAction?> _showAdhkarSettingsMenu(
  BuildContext context, {
  bool rootNavigator = false,
}) => showModalBottomSheet<_AdhkarSettingsAction>(
  context: context,
  useRootNavigator: rootNavigator,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (sheet) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (action, label, icon) in [
            (
              _AdhkarSettingsAction.smart,
              sheet.tr('settings.smartReminders', fallback: 'التنبيهات الذكية'),
              Icons.notifications_active_outlined,
            ),
            (
              _AdhkarSettingsAction.display,
              sheet.tr('adhkar.settings'),
              Icons.tune,
            ),
            (
              _AdhkarSettingsAction.reminders,
              sheet.tr('adhkar.remindersMenu'),
              Icons.schedule_outlined,
            ),
          ])
            ListTile(
              key: ValueKey('adhkar-settings-${action.name}'),
              leading: Icon(icon),
              title: Text(label),
              trailing: const Icon(Icons.navigate_next),
              onTap: () => Navigator.pop(sheet, action),
            ),
        ],
      ),
    ),
  ),
);

Future<void> _openAdhkarReminderSettings(
  BuildContext context,
  ReligiousController religious,
  _AdhkarSettingsAction action,
) => openReminderSettings(
  context,
  religious,
  kind: action == _AdhkarSettingsAction.smart
      ? SettingKind.notifications
      : SettingKind.reminders,
);

Future<T?> _showAdhkarDisplaySettings<T>(
  BuildContext context, {
  required AdhkarPreferences settings,
  required Future<void> Function() onSave,
  required bool volumeSupported,
  String? title,
  bool useRootNavigator = false,
}) async {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    useRootNavigator: useRootNavigator,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .82,
      maxChildSize: .95,
      builder: (context, scroll) => StatefulBuilder(
        builder: (context, update) {
          void change(VoidCallback action) {
            update(action);
            unawaited(onSave());
          }

          Widget toggle(
            String key,
            String label,
            bool value,
            ValueChanged<bool> changeValue, {
            bool enabled = true,
          }) => SwitchListTile(
            key: ValueKey('adhkar-setting-$key'),
            title: Text(label),
            value: value,
            onChanged: enabled ? (v) => change(() => changeValue(v)) : null,
            contentPadding: EdgeInsets.zero,
          );
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ??
                            context.tr(
                              'requested.display',
                              fallback: 'عرض الأذكار وطريقة القراءة',
                            ),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('adhkar-settings-close'),
                      tooltip: context.adhkarLabel('تم'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                  children: [
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (mode, label) in [
                          (DhikrReadingMode.cards, 'أفقي'),
                          (DhikrReadingMode.list, 'عمودي'),
                          (DhikrReadingMode.focus, 'قراءة مركّزة'),
                        ])
                          ChoiceChip(
                            key: ValueKey('adhkar-mode-${mode.name}'),
                            label: Text(context.adhkarLabel(label)),
                            selected: settings.mode == mode,
                            onSelected: (_) =>
                                change(() => settings.mode = mode),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: settings.font,
                      decoration: _input(context, context.adhkarLabel('الخط')),
                      items: [
                        for (final (id, label) in [
                          ('QuranUI', context.adhkarLabel('القاهرة')),
                          ('Tajawal', context.adhkarLabel('تجوال')),
                          ('AmiriQuran', context.adhkarLabel('أميري')),
                        ])
                          DropdownMenuItem(value: id, child: Text(label)),
                      ],
                      onChanged: (v) {
                        if (v != null) change(() => settings.font = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.tr(
                        'adhkar.fontSize',
                        args: {
                          'size': adhkarNumber(context, settings.size.round()),
                        },
                      ),
                    ),
                    Slider(
                      value: settings.size,
                      min: 16,
                      max: 42,
                      divisions: 26,
                      onChanged: (v) => change(() => settings.size = v),
                    ),
                    toggle(
                      'zero',
                      context.adhkarLabel('اهتزاز عند الصفر'),
                      settings.hapticZero,
                      (v) => settings.hapticZero = v,
                    ),
                    toggle(
                      'every',
                      context.adhkarLabel('اهتزاز عند كل ضغطة'),
                      settings.hapticEvery,
                      (v) => settings.hapticEvery = v,
                    ),
                    toggle(
                      'hide',
                      context.adhkarLabel('إخفاء الذكر عند الصفر'),
                      settings.hideCompleted,
                      (v) => settings.hideCompleted = v,
                    ),
                    toggle(
                      'tap',
                      context.adhkarLabel('العدّ بالضغط على نص الذكر'),
                      settings.tapText,
                      (v) => settings.tapText = v,
                    ),
                    const Divider(),
                    toggle(
                      'auto',
                      context.tr(
                        'requested.autoAdvance',
                        fallback: 'الانتقال تلقائيًا عند اكتمال العدد',
                      ),
                      settings.autoAdvance,
                      (v) => settings.autoAdvance = v,
                    ),
                    toggle(
                      'dim',
                      context.tr(
                        'requested.readingDark',
                        fallback: 'الوضع الداكن أثناء القراءة',
                      ),
                      settings.dim,
                      (v) => settings.dim = v,
                    ),
                    toggle(
                      'volume',
                      context.adhkarLabel('العدّ بأزرار الصوت في جلسة أندرويد'),
                      settings.volumeKeys,
                      (v) => settings.volumeKeys = v,
                      enabled: volumeSupported,
                    ),
                    toggle(
                      'exit',
                      context.adhkarLabel('تأكيد مغادرة الأذكار'),
                      settings.confirmExit,
                      (v) => settings.confirmExit = v,
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.adhkarLabel('تم')),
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
}
