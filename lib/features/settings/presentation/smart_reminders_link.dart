import 'package:flutter/material.dart';
import '../../../core/localization/app_localization.dart';
import '../../../settings_pages.dart';
import '../../religious_content/data/religious_controller.dart';
import '../../adhkar/data/adhkar_repository.dart';
import '../data/reminder_controller.dart';

/// Standalone readers can open the same settings without creating a second
/// native reminder owner. The root app supplies its existing controller.
class SmartRemindersScope extends InheritedWidget {
  const SmartRemindersScope({
    super.key,
    required this.load,
    required super.child,
  });
  final Future<ReminderController?> Function() load;
  static SmartRemindersScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SmartRemindersScope>();
  @override
  bool updateShouldNotify(SmartRemindersScope oldWidget) =>
      load != oldWidget.load;
}

Future<void> openReminderSettings(
  BuildContext context,
  ReligiousController religious, {
  SettingKind kind = SettingKind.notifications,
}) async {
  final shared = SmartRemindersScope.maybeOf(context);
  ReminderController? owned;
  final reminders = shared != null
      ? await shared.load()
      : owned = ReminderController(
          await religious.activity,
          await AdhkarRepository.load(religious.quran.repository!),
        );
  if (!context.mounted) {
    owned?.dispose();
    return;
  }
  try {
    if (owned != null) await owned.initialize();
    if (!context.mounted) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsDetailPage(kind: kind, reminders: reminders),
      ),
    );
  } finally {
    owned?.dispose();
  }
}

class SmartRemindersLink extends StatelessWidget {
  const SmartRemindersLink({super.key, required this.controller});
  final ReligiousController controller;
  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('smart-reminders-link'),
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.notifications_active_outlined),
    title: Text(
      context.tr('settings.smartReminders', fallback: 'التنبيهات الذكية'),
    ),
    onTap: () => openReminderSettings(context, controller),
  );
}
