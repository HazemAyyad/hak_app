import '../../religious_activity/data/activity_models.dart';
import 'app_settings.dart';
import '../../../core/localization/interface_messages.dart';

class ReminderJob {
  const ReminderJob({
    required this.id,
    required this.title,
    required this.body,
    required this.route,
    required this.minute,
    this.weekday,
    this.start,
    this.end,
    this.interval,
    this.at,
    this.alertMode,
    this.voice,
    this.fullAdhan = false,
    this.volume,
    this.showAdhanScreen,
    this.stopAdhanOnFlip,
    this.stopAdhanOnKey,
    this.iqamaMinutes,
    this.reminderVariant,
    this.dhikrSound,
    this.dhikrRecitation,
    this.dhikrDelivery,
    this.overlay,
  });
  final String id, title, body, route;
  final int minute;
  final int? weekday, interval, at, volume, iqamaMinutes;
  final bool? showAdhanScreen, stopAdhanOnFlip, stopAdhanOnKey;
  final String? start, end;
  final String? alertMode, voice, reminderVariant;
  final String? dhikrSound;
  final String? dhikrRecitation;
  final String? dhikrDelivery;
  final bool fullAdhan;
  final bool? overlay;
  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'route': route,
    'minute': minute,
    'weekday': ?weekday,
    'interval': ?interval,
    'start': ?start,
    'end': ?end,
    'at': ?at,
    'alertMode': ?alertMode,
    'voice': ?voice,
    'reminderVariant': ?reminderVariant,
    'dhikrSound': ?dhikrSound,
    'dhikrRecitation': ?dhikrRecitation,
    'dhikrDelivery': ?dhikrDelivery,
    'overlay': ?overlay,
    if (alertMode == 'adhan') 'fullAdhan': fullAdhan,
    'volume': ?volume,
    'showAdhanScreen': ?showAdhanScreen,
    'stopAdhanOnFlip': ?stopAdhanOnFlip,
    'stopAdhanOnKey': ?stopAdhanOnKey,
    'iqamaMinutes': ?iqamaMinutes,
  };
}

/// Pure plan: no permission prompts, device timers, invented prayer times, or
/// remote messages. Native schedulers replace this namespace idempotently.
List<ReminderJob> reminderPlan(
  AppSettings settings,
  List<PersonalEntity> entities,
  List<ReligiousActivityEvent> history, {
  InterfaceMessages? messages,
  bool? hasSmartContent,
}) {
  if (!settings.flag('enabled')) return [];
  final labels = messages ?? InterfaceMessages.bundled('ar');
  final jobs = <ReminderJob>[];
  const kinds = ['morning', 'evening', 'sleep', 'dailyWird', 'messages'];
  for (final kind in kinds) {
    if (!settings.flag(kind)) continue;
    final dhikr = const {'morning', 'evening', 'sleep'}.contains(kind);
    final delivery = kind == 'morning' || kind == 'evening'
        ? settings.text('$kind.delivery', 'silent')
        : null;
    jobs.add(
      ReminderJob(
        id: '${settings.scope}:$kind',
        title: labels.text('reminder.$kind'),
        body: labels.text(
          'reminder.timeFor',
          args: {'name': labels.text('reminder.$kind')},
        ),
        route: dhikr
            ? 'adhkar-$kind'
            : kind == 'dailyWird'
            ? 'quran'
            : kind == 'messages'
            ? 'library'
            : 'adhkar',
        minute: settings.time(kind),
        alertMode: delivery == 'silent' ? 'silent' : (dhikr ? 'dhikr' : null),
        voice: dhikr ? 'dhikr-$kind' : null,
        dhikrSound: delivery == 'voice'
            ? 'shami'
            : (dhikr ? settings.text('$kind.sound', 'default') : null),
        dhikrRecitation: delivery == 'voice'
            ? null
            : dhikr
            ? settings.text('$kind.recitation', 'default')
            : null,
        volume: dhikr
            ? (delivery == 'silent' ||
                      (delivery == null && !settings.flag('sound'))
                  ? 0
                  : 100)
            : null,
        showAdhanScreen: dhikr ? delivery != 'silent' : null,
        dhikrDelivery: delivery,
      ),
    );
  }
  for (final k in entities.whereType<QuranKhatma>()) {
    final completed = history.any(
      (e) =>
          e.sessionId == k.id &&
          e.epoch == k.activeEpoch &&
          e.subjectId == 'khatma:complete' &&
          e.kind == ActivityKind.complete,
    );
    if (k.archived == true || k.reminderMinutes == null || completed) continue;
    final allDays = k.reminderWeekdays.length == 7;
    for (final weekday in allDays ? <int?>[null] : k.reminderWeekdays) {
      jobs.add(
        ReminderJob(
          id: '${settings.scope}:khatma:${k.id}:${k.activeEpoch}${weekday == null ? '' : ':$weekday'}',
          title: labels.text('reminder.khatma'),
          body: k.title,
          route: 'khatma',
          minute: k.reminderMinutes!,
          start: k.startDate,
          end: k.endDate,
          weekday: weekday,
          overlay: k.reminderOverlay ? true : null,
        ),
      );
    }
  }
  if (settings.flag('smart') &&
      (hasSmartContent ?? settings.content.isNotEmpty)) {
    jobs.add(
      ReminderJob(
        id: '${settings.scope}:smart',
        title: labels.text('reminder.smart'),
        body: '',
        route: 'adhkar',
        minute: 0,
        interval: settings.number('frequency', 5),
        alertMode: 'silent',
      ),
    );
  }
  return jobs..sort((a, b) => a.id.compareTo(b.id));
}
