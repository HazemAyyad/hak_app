import 'smart_reminder_adhkar.dart';
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../adhkar/data/adhkar_repository.dart';
import '../../religious_activity/data/activity_controller.dart';
import '../../religious_activity/data/activity_models.dart';
import 'app_settings.dart';
import 'reminder_plan.dart';
import '../../prayer/data/prayer_controller.dart';
import '../../prayer/data/adhan_library.dart';
import '../../prayer/data/prayer_alert.dart';
import '../../../core/localization/interface_messages.dart';

class ReminderDeviceState {
  const ReminderDeviceState({
    this.supported = false,
    this.allowed = false,
    this.overlay = false,
    this.overlayRunning = false,
    this.pending = 0,
    this.platform = 'unsupported',
    this.speech = false,
    this.exact = false,
    this.fullScreen = false,
  });
  factory ReminderDeviceState.fromMap(Map data) => ReminderDeviceState(
    supported: true,
    allowed: data['allowed'] == true,
    overlay: data['overlay'] == true,
    overlayRunning: data['overlayRunning'] == true,
    pending: data['pending'] as int? ?? 0,
    platform: data['platform'] as String? ?? 'unsupported',
    speech: data['speech'] == true,
    exact: data['exact'] == true,
    fullScreen: data['fullScreen'] == true,
  );
  final bool supported, allowed, overlay, overlayRunning, speech;
  final bool exact, fullScreen;
  final int pending;
  final String platform;
}

/// Serializes account switches and edits so an obsolete asynchronous plan can
/// never finish after the current account's cancellation/replacement.
class ReminderController extends ChangeNotifier {
  ReminderController(
    this.activity,
    this._bundledCatalog, {
    MethodChannel? channel,
    this.onOpen,
    this.prayer,
    this.adhanLibrary,
  }) : channel =
           channel ??
           const MethodChannel('com.haqfoundation.haq_app/reminders') {
    catalog = _bundledCatalog;
    settings = AppSettings(activity.quran.preferences!, activity.scope);
    settings.addListener(_settingsChanged);
    activity.addListener(_activityChanged);
    prayer?.scheduleChanged.addListener(_changed);
    this.channel.setMethodCallHandler((call) async {
      if (call.method == 'permissionChanged') {
        await reconcile(force: true);
      }
      if (call.method == 'open' && call.arguments is String) {
        onOpen?.call(call.arguments as String);
      }
    });
  }
  final ReligiousActivityController activity;
  final AdhkarRepository _bundledCatalog;
  late AdhkarRepository catalog;
  List<String>? _publishedSmartIds;
  int? _floatingSnoozeMinutes;
  int get defaultSnoozeMinutes => _floatingSnoozeMinutes ?? 10;
  bool _controlsDailyGroups = false;
  final MethodChannel channel;
  final void Function(String)? onOpen;
  final PrayerController? prayer;
  final AdhanLibrary? adhanLibrary;
  late AppSettings settings;
  ReminderDeviceState device = const ReminderDeviceState();
  String? error;
  Future<void> _jobs = Future.value();
  Timer? _debounce;
  bool _disposed = false;
  Map<String, String> content = {};
  Map<String, String> selectableSmartContent = {};
  String? _fingerprint;
  InterfaceMessages messages = InterfaceMessages.bundled('ar');
  bool get usesPublishedSmartContent => _publishedSmartIds != null;
  List<String> get smartIds => (_publishedSmartIds ?? settings.content)
      .where(content.containsKey)
      .toList(growable: false);

  void setPublishedContent(
    AdhkarRepository next,
    List<String>? smartIds, {
    bool controlsDailyGroups = false,
    int? floatingSnoozeMinutes,
  }) {
    if (_disposed ||
        (identical(catalog, next) &&
            listEquals(_publishedSmartIds, smartIds) &&
            _controlsDailyGroups == controlsDailyGroups &&
            _floatingSnoozeMinutes == floatingSnoozeMinutes)) {
      return;
    }
    catalog = next;
    _publishedSmartIds = smartIds;
    _controlsDailyGroups = controlsDailyGroups;
    _floatingSnoozeMinutes = floatingSnoozeMinutes;
    _changed();
  }

  List<String>? _publishedDailyRecordings(String kind) {
    if (!_controlsDailyGroups) return null;
    final id = 'daily:$kind';
    final group = catalog.groups.where((group) => group.id == id).firstOrNull;
    final original = _bundledCatalog.groups
        .where((group) => group.id == id)
        .firstOrNull;
    if (group == null) return const [];
    final matched = [
      for (final key in group.itemIds)
        if (catalog.items[key]?.text == _bundledCatalog.items[key]?.text &&
            catalog.items[key]?.audioUrl ==
                _bundledCatalog.items[key]?.audioUrl)
          key,
    ];
    return listEquals(group.itemIds, original?.itemIds) &&
            matched.length == group.itemIds.length
        ? null
        : matched;
  }

  void restoreBundledContent() => setPublishedContent(_bundledCatalog, null);

  void setInterfaceMessages(InterfaceMessages next) {
    if (_disposed ||
        (messages.code == next.code &&
            mapEquals(messages.strings, next.strings))) {
      return;
    }
    messages = next;
    _changed();
  }

  Future<void> initialize() async {
    await reconcile();
    if (_disposed) return;
    try {
      final route = await channel.invokeMethod<String>('pendingOpen');
      if (!_disposed && route != null) onOpen?.call(route);
    } on MissingPluginException {
      /* Desktop/test: no native capability. */
    }
  }

  Future<void> reloadBackup() async {
    await settings.flush();
    settings.removeListener(_settingsChanged);
    settings.dispose();
    settings = AppSettings(activity.quran.preferences!, activity.scope)
      ..addListener(_settingsChanged);
    prayer?.reloadBackup();
    _fingerprint = null;
    notifyListeners();
    await reconcile(force: true);
  }

  void _changed() {
    if (_disposed) return;
    notifyListeners();
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 150),
      () => unawaited(reconcile()),
    );
  }

  void _settingsChanged() {
    prayer?.tick();
    _changed();
  }

  void _activityChanged() {
    if (_disposed) return;
    if (settings.scope != activity.scope) {
      settings.removeListener(_settingsChanged);
      settings.dispose();
      settings = AppSettings(activity.quran.preferences!, activity.scope)
        ..addListener(_settingsChanged);
      content = {};
      selectableSmartContent = {};
      device = const ReminderDeviceState();
      _fingerprint = null;
      // Cancel private notifications immediately, before reading another scope.
      unawaited(reconcile());
      notifyListeners();
    } else {
      _changed();
    }
  }

  Future<void> reconcile({bool force = false}) {
    final job = _jobs.then((_) async {
      if (_disposed) return;
      final scope = activity.scope, config = settings;
      try {
        // The native side stores a scope too; switching it clears delivered,
        // pending, snoozed and overlay content before new private data is read.
        try {
          await channel.invokeMethod<void>('scope', scope);
          final state = await channel.invokeMapMethod<String, dynamic>(
            'status',
          );
          if (_disposed || activity.scope != scope) return;
          device = ReminderDeviceState.fromMap(state ?? {});
        } on MissingPluginException {
          /* Still load real preview content. */
        }
        final entities = await activity.store.entities(scope);
        final history = await activity.store.events(scope);
        if (_disposed || activity.scope != scope) return;
        selectableSmartContent = {
          ...smartReminderAdhkar,
          for (final item in entities.whereType<PersonalDhikr>())
            item.id: item.text,
        };
        content = {
          for (final item in catalog.items.values) item.id: item.text,
          if (!usesPublishedSmartContent) ...selectableSmartContent,
        };
        final selected = config.flag('enabled') && config.flag('smart')
            ? smartIds.map((id) => content[id]!).toList()
            : <String>[];
        final dailyRecordings = <String, List<String>>{
          for (final kind in ['morning', 'evening', 'sleep'])
            if (_publishedDailyRecordings(kind) case final ids?) kind: ids,
        };
        final hiddenDailyRoutes = {
          if (_controlsDailyGroups)
            for (final kind in ['morning', 'evening', 'sleep'])
              if (!catalog.groups.any((group) => group.id == 'daily:$kind'))
                'adhkar-$kind',
        };
        final plan = [
          ...reminderPlan(
            config,
            entities,
            history,
            messages: messages,
            hasSmartContent: selected.isNotEmpty,
          ).where((job) => !hiddenDailyRoutes.contains(job.route)),
          if (config.flag('enabled') && prayer?.scope == scope)
            ...prayer!.reminderJobs(
              includeFridayReminders: config.flag('friday'),
            ),
        ];
        final payload = <String, Object>{
          'scope': scope,
          'ui': messages.nativePayload,
          'jobs': plan.map((j) => j.toJson()).toList(),
          'sound': config.flag('sound'),
          'dhikrSounds': {
            for (final kind in ['morning', 'evening', 'sleep'])
              kind: config.text('$kind.sound', 'default'),
          },
          'dhikrRecitations': {
            for (final kind in ['morning', 'evening', 'sleep'])
              kind: config.text('$kind.recitation', 'default'),
          },
          if (dailyRecordings.isNotEmpty)
            'publishedDailyRecordings': dailyRecordings,
          'snooze': config.number('snooze', 10),
          'floatingSnoozeMinutes': config.number(
            'snooze',
            _floatingSnoozeMinutes ?? 10,
          ),
          'startup': config.flag('startup'),
          'type': config.text('type', 'center'),
          'smartItems': selected,
          if (usesPublishedSmartContent) 'publishedSmartOrder': true,
          'ordered': usesPublishedSmartContent || config.flag('ordered'),
          'speech': config.flag('speech'),
          ..._floatingAppearance(config),
        };
        final fingerprint = jsonEncode(payload);
        payload['signature'] = sha256
            .convert(utf8.encode(fingerprint))
            .toString();
        if (force || fingerprint != _fingerprint) {
          final bundledVoices = plan
              .where((job) => job.alertMode == 'adhan')
              .map((job) => job.voice)
              .whereType<String>()
              .where((id) => adhanVoiceById(id)?.bundled == true)
              .toSet();
          if (bundledVoices.isNotEmpty &&
              device.supported &&
              (device.platform == 'android' || device.platform == 'ios')) {
            final library =
                adhanLibrary ??
                AdhanLibrary(
                  preparePair: (id, path, shortPath) async =>
                      await channel.invokeMethod<bool>('prepareAdhan', {
                        'id': id,
                        'path': path,
                        'shortPath': shortPath,
                      }) ==
                      true,
                );
            try {
              await library.initialize();
              for (final id in bundledVoices) {
                if (!await library.prepareVoice(id)) {
                  throw StateError('Unable to prepare adhan');
                }
              }
            } finally {
              if (adhanLibrary == null) library.dispose();
            }
            if (_disposed || activity.scope != scope) return;
          }
          await channel.invokeMethod<void>('replace', payload);
          _fingerprint = fingerprint;
        }
        final state = await channel.invokeMapMethod<String, dynamic>('status');
        if (_disposed || activity.scope != scope) return;
        device = ReminderDeviceState.fromMap(state ?? {});
        error = state?['failed'] == true
            ? messages.text('reminder.scheduleFailed')
            : null;
      } on MissingPluginException {
        device = const ReminderDeviceState();
      } catch (_) {
        error = messages.text('reminder.replaceFailed');
      }
      if (!_disposed) notifyListeners();
    });
    _jobs = job;
    return job;
  }

  Map<String, Object> _floatingAppearance(AppSettings config) => {
    'transparent': config.flag('transparent'),
    'position': config.text('position', 'top'),
    'font': config.text('font', 'Cairo'),
    'fontSize': config.number('fontSize', 20),
    'hide': config.number('hide', -1),
    'background': config.number('background', 0xFF2A8C82),
    'border': config.number('border', 0xFFC7A45A),
    'textColor': config.number('textColor', 0xFFFFFCF7),
    'effects': config.flag('effects'),
    'showSmartSnooze': config.flag('showSmartSnooze'),
    'animation': config.text('animation', 'zoom'),
  };

  Future<bool> previewFloating(String text) async {
    if (_disposed || device.platform != 'android') return false;
    try {
      await channel.invokeMethod<void>('previewFloating', {
        ..._floatingAppearance(settings),
        'ui': messages.nativePayload,
        'floatingSnoozeMinutes': settings.number(
          'snooze',
          _floatingSnoozeMinutes ?? 10,
        ),
        'text': text,
      });
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> action(String name) async {
    if (_disposed) return;
    try {
      await settings.flush();
      await reconcile();
      if (_disposed) return;
      await channel.invokeMethod<void>(name);
      if (!_disposed) await reconcile();
    } on MissingPluginException {
      if (!_disposed) {
        device = const ReminderDeviceState();
        notifyListeners();
      }
    } catch (_) {
      if (!_disposed) {
        error = messages.text('reminder.actionFailed');
        notifyListeners();
      }
    }
  }

  Future<void> flush() async {
    await settings.flush();
    await _jobs;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    activity.removeListener(_activityChanged);
    prayer?.scheduleChanged.removeListener(_changed);
    settings.removeListener(_settingsChanged);
    settings.dispose();
    channel.setMethodCallHandler(null);
    super.dispose();
  }
}
