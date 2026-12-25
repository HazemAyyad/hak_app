import 'features/association/presentation/association_voice_call_page.dart';
import 'features/association/presentation/association_permissions.dart';
import 'features/association/presentation/association_conversations_page.dart';
import 'features/account/data/account_settings_sync.dart';
import 'features/prayer/presentation/home_prayer_icon.dart';
import 'features/prayer/presentation/home_prayer_compass.dart';
import 'dart:math' as math;
import 'dart:async';
import 'core/presentation/section_guide.dart';
import 'features/settings/presentation/smart_reminders_link.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'features/association/data/native_voice_push.dart';
import 'core/presentation/faith_icon.dart';
import 'core/presentation/khatma_icon.dart';
import 'features/sharing/share_card.dart';
import 'features/association/data/account_push.dart';
import 'features/association/presentation/association_inbox_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_appearance.dart';
import 'core/branding/haq_logo.dart';
import 'core/localization/content_presentation.dart';
import 'app_experience.dart';
import 'app_refresh.dart';
import 'settings_pages.dart';
import 'features/quran/data/quran_controller.dart';
import 'features/quran/data/quran_sync.dart' show QuranAccount;
import 'features/quran/data/quran_repository.dart';
import 'features/religious_content/data/religious_catalog.dart';
import 'features/quran/presentation/quran_host.dart';
import 'features/quran/presentation/quran_playback_download.dart';
import 'features/quran/presentation/quran_reader.dart';
import 'features/religious_content/data/religious_controller.dart';
import 'features/religious_content/presentation/religious_host.dart';
import 'features/tasbih/presentation/tasbih_page.dart';
import 'features/progress/presentation/progress_page.dart';
import 'features/progress/presentation/progress_summary.dart';
import 'features/progress/data/progress_controller.dart';
import 'features/sakinah/presentation/sakinah_page.dart';
import 'features/important_days/important_days_page.dart';
import 'features/adhkar/data/adhkar_repository.dart';
import 'features/adhkar/presentation/adhkar_host.dart'
    show openAdhkarDisplaySettings;
import 'features/settings/data/reminder_controller.dart';
import 'features/settings/data/app_settings.dart';
import 'features/home_widgets/home_widget_bridge.dart';
import 'features/prayer/data/prayer_controller.dart';
import 'features/prayer/data/next_prayer_notification.dart';
import 'features/prayer/data/prayer_models.dart';
import 'features/prayer/presentation/prayer_page.dart';
import 'features/account/presentation/account_hub.dart';
import 'features/account/data/app_session.dart';
import 'features/admin/presentation/admin_page.dart';
import 'features/admin/data/managed_app_content.dart';
import 'features/association/presentation/association_home.dart';
import 'core/localization/app_localization.dart';
import 'core/localization/interface_messages.dart';
import 'core/localization/language_page.dart';
import 'core/localization/ui_text.dart';
import 'features/quran/presentation/quran_widgets.dart';
import 'features/prayer/presentation/prayer_labels.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'features/community/data/community_controller.dart';
import 'features/community/data/public_push.dart';
import 'features/community/presentation/community_page.dart';
import 'features/assistant/data/assistant_controller.dart';
import 'features/assistant/presentation/assistant_page.dart';
import 'startup/startup_flow.dart';
import 'features/articles/data/home_article.dart';
import 'features/articles/presentation/home_articles_page.dart';

import 'navigation/app_section.dart';
import 'navigation/app_bottom_navigation.dart';
import 'navigation/feature_routes.dart';
import 'navigation/more_page.dart';
import 'navigation/section_entry_page.dart';

part 'home_widgets.dart';
part 'home_search.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    FirebaseMessaging.onBackgroundMessage(nativeVoiceFirebaseBackground);
  }
  final preferences = await SharedPreferences.getInstance();
  runApp(HaqApp(appearance: AppAppearance(preferences)));
}

class AppColors {
  static const navy = Color(0xFF102A43);
  static const teal = Color(0xFF2A8C82);
  static const deepTeal = Color(0xFF08675F);
  static const gold = Color(0xFFC7A45A);
  static const ivory = Color(0xFFF7F2E0);
  static const text = Color(0xFF1B2530);
  static const muted = Color(0xFF6B7280);
}

class HaqApp extends StatefulWidget {
  const HaqApp({
    super.key,
    this.appearance,
    this.quranController,
    this.religiousController,
    this.showStartup = true,
    this.appSessionFactory,
  });
  final AppAppearance? appearance;
  final QuranController? quranController;
  final ReligiousController? religiousController;
  final bool showStartup;
  final AppSession Function(QuranAccount)? appSessionFactory;

  @override
  State<HaqApp> createState() => _HaqAppState();
}

class _HaqAppState extends State<HaqApp> {
  AppAppearance? _appearance;
  AppLocalization? _localization;
  final _experience = AppExperienceController();
  late final _navigationObserver = _experience.observer('root');

  @override
  void initState() {
    super.initState();
    if (widget.appearance != null) {
      _appearance = widget.appearance;
      unawaited(_loadLocalization(_appearance!.preferences));
    } else {
      SharedPreferences.getInstance().then((preferences) {
        if (mounted) {
          setState(() => _appearance = AppAppearance(preferences));
          unawaited(_loadLocalization(preferences));
        }
      });
    }
  }

  Future<void> _loadLocalization(SharedPreferences preferences) async {
    final localization = AppLocalization(preferences);
    _localization = localization;
    await localization.initialize();
    if (mounted) unawaited(localization.refreshArabic());
  }

  void _toggleTheme() {
    final appearance = _appearance!;
    appearance.setMode(
      appearance.effectiveMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark,
    );
  }

  @override
  void dispose() {
    _experience.dispose();
    _localization?.dispose();
    if (widget.appearance == null) _appearance?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = _appearance;
    final localization = _localization;
    if (appearance == null || localization == null) return SizedBox.shrink();
    return LocalizationScope(
      controller: localization,
      child: AppearanceScope(
        controller: appearance,
        child: ListenableBuilder(
          listenable: Listenable.merge([appearance, localization]),
          builder: (context, _) => MaterialApp(
            navigatorKey: _experience.navigatorKey,
            navigatorObservers: [_navigationObserver, prayerRoutes],
            debugShowCheckedModeBanner: false,
            title: 'حق',
            themeMode: appearance.effectiveMode,
            locale: localization.language.locale,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: localization.languages
                .where(
                  (language) =>
                      GlobalMaterialLocalizations.delegate.isSupported(
                        language.locale,
                      ) &&
                      GlobalCupertinoLocalizations.delegate.isSupported(
                        language.locale,
                      ),
                )
                .map((language) => language.locale)
                .toList(),
            theme: _theme(Brightness.light),
            darkTheme: _theme(Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(
                  MediaQuery.textScalerOf(context).scale(1) *
                      appearance.fontScale,
                ),
              ),
              child: ContentPresentationScope(
                child: AppRefreshHost(
                  onRefresh: () =>
                      _experience.refreshCurrent?.call() ??
                      Future<void>.value(),
                  child: AppExperienceOverlay(
                    controller: _experience,
                    child: child!,
                  ),
                ),
              ),
            ),
            home: widget.showStartup
                ? StartupFlow(
                    preferences: appearance.preferences,
                    child: HomePage(
                      onToggleTheme: _toggleTheme,
                      offerPrayerLocation: true,
                      quranController: widget.quranController,
                      religiousController: widget.religiousController,
                      appSessionFactory: widget.appSessionFactory,
                    ),
                  )
                : HomePage(
                    onToggleTheme: _toggleTheme,
                    quranController: widget.quranController,
                    religiousController: widget.religiousController,
                    appSessionFactory: widget.appSessionFactory,
                  ),
          ),
        ),
      ),
    );
  }

  ThemeData _theme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final appearance = _appearance!;
    final accent = AppAccent(
      appearance.color,
      brightness,
      darkStyle: appearance.darkStyle,
    );
    var scheme = ColorScheme.fromSeed(
      seedColor: _appearance!.color.seed,
      brightness: brightness,
      primary: accent.original ? AppColors.teal : accent.primary,
      onPrimary: accent.original
          ? null
          : isDark
          ? AppColors.navy
          : Colors.white,
      secondary: AppColors.gold,
      surface: isDark ? Color(0xFF132331) : Color(0xFFFFFCF7),
    );
    if (accent.black) {
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceDim: Colors.black,
        surfaceBright: const Color(0xFF282828),
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: AppPalette.blackSurface,
        surfaceContainer: AppPalette.blackNeutral,
        surfaceContainerHigh: const Color(0xFF242424),
        surfaceContainerHighest: const Color(0xFF303030),
        outlineVariant: AppPalette.blackBorder,
      );
    }
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      extensions: [accent],
      scaffoldBackgroundColor: accent.black
          ? Colors.black
          : isDark
          ? const Color(0xFF081722)
          : const Color(0xFFFFFCF7),
      fontFamily: _appearance!.font.family,
      navigationBarTheme: NavigationBarThemeData(
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 26,
            color: states.contains(WidgetState.selected)
                ? (accent.original ? _homeTeal : accent.primary)
                : isDark
                ? const Color(0xFFB8DFE5)
                : AppColors.navy,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: _appearance!.font.family,
            fontSize: 10,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? (accent.original ? _homeTeal : accent.primary)
                : isDark
                ? const Color(0xFFC6D6DE)
                : const Color(0xFF71869A),
          ),
        ),
      ),
      textTheme: ThemeData(brightness: brightness).textTheme.apply(
        fontFamily: _appearance!.font.family,
        bodyColor: isDark ? Color(0xFFF1F5F9) : AppColors.text,
        displayColor: isDark ? Color(0xFFF1F5F9) : AppColors.navy,
      ),
      cardTheme: CardThemeData(
        color: accent.black
            ? AppPalette.blackSurface
            : isDark
            ? const Color(0xFF132331)
            : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onToggleTheme,
    this.quranController,
    this.religiousController,
    this.appSessionFactory,
    this.offerPrayerLocation = false,
  });

  final bool offerPrayerLocation;
  final VoidCallback onToggleTheme;
  final QuranController? quranController;
  final ReligiousController? religiousController;
  final AppSession Function(QuranAccount)? appSessionFactory;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final _homeWidgets = HomeWidgetBridge(_openHomeWidget);
  AppAppearance? _widgetAppearance;
  late final _nextPrayerNotification = NextPrayerNotificationBridge(
    _openReminder,
  );
  AppSection _section = AppSection.home;
  final _visited = <AppSection>{AppSection.home, AppSection.quran};
  final _openFeatureRoutes = <String>{};
  bool _quranFullscreen = false;
  bool _adhkarReading = false;
  late final QuranController _quran;
  final _quranKey = GlobalKey<QuranHostState>();
  final _religiousKey = GlobalKey<ReligiousHostState>();
  final _adhkarKey = GlobalKey<AdhkarSectionPageState>();
  late final ReligiousController _religious;
  ReminderController? _reminders;
  PrayerController? _prayer;
  Future<ReminderController?>? _preparingReminders;
  bool _religiousOpen = false;
  AppSection _religiousOrigin = AppSection.more;
  bool _guidePending = false;
  String? _religiousInitialCategory;
  AppExperienceController? _experience;
  late final AssistantController _assistant;
  PublicPushController? _publicPush;
  AccountPushController? _accountPush;
  late final AppSession _appSession;
  late final AccountSettingsSync _settingsSync;
  int _accountRedirectedRevision = -1;
  int _locationPromptRevision = -1;
  bool _previousBeneficiaryAccess = false;
  bool _incomingVoiceOpen = false;
  Timer? _dailyCardTimer;
  void _armDailyCardClock() {
    _dailyCardTimer?.cancel();
    final now = DateTime.now();
    _dailyCardTimer = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now) +
          const Duration(seconds: 1),
      () {
        if (!mounted) return;
        setState(() {});
        _armDailyCardClock();
      },
    );
  }

  void _accountSessionChanged() {
    final admin = _appSession.admin;
    final beneficiary =
        _appSession.beneficiary && _appSession.sessionRevision > 0;
    final locationRequired =
        _appSession.verified &&
        !admin &&
        _appSession.profile?['beneficiary_location_required'] == true;
    final lostLocationAccess = _previousBeneficiaryAccess && locationRequired;
    _previousBeneficiaryAccess = beneficiary;
    if (mounted && lostLocationAccess) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _appSession.profile?['beneficiary_location_required'] == true) {
          _returnFromAssociation();
        }
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    if (mounted &&
        locationRequired &&
        !kIsWeb &&
        [
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform) &&
        _locationPromptRevision != _appSession.sessionRevision) {
      final revision = _locationPromptRevision = _appSession.sessionRevision;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted ||
            _appSession.sessionRevision != revision ||
            _incomingVoiceOpen) {
          return;
        }
        await verifyAssociationLocationIfGranted(
          _appSession,
          requestPermission: true,
        );
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    if (!mounted ||
        (!admin && !beneficiary) ||
        _accountRedirectedRevision == _appSession.sessionRevision) {
      return;
    }
    final revision = _accountRedirectedRevision = _appSession.sessionRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _appSession.sessionRevision != revision ||
          _incomingVoiceOpen)
        return;
      final navigator = Navigator.of(context, rootNavigator: true);
      if (_appSession.admin) {
        navigator.popUntil((route) => route.isFirst);
        unawaited(_openAdmin());
      } else if (_appSession.beneficiary) {
        navigator.popUntil((route) => route.isFirst);
        navigator.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/association/services'),
            builder: (_) => AssociationHome(
              session: _appSession,
              accountPush: _accountPush,
              onReturnToHaq: _returnFromAssociation,
            ),
          ),
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _refreshAssociationEligibilityOnResume() async {
    await _appSession.refresh();
    if (!mounted || !_appSession.verified || _appSession.admin) return;
    if (_appSession.profile?['beneficiary_location_restricted'] == true) {
      await verifyAssociationLocationIfGranted(_appSession, revalidate: true);
    }
  }

  Future<void> _openAdmin() async {
    if (!_appSession.admin) return;
    final openHaq = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<bool>(
        settings: const RouteSettings(name: '/admin'),
        builder: (_) => AdminPage(session: _appSession),
      ),
    );
    if (mounted && openHaq == true) _selectSection(AppSection.home);
  }

  void _returnFromAssociation() {
    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route.isFirst);
    unawaited(_selectSection(AppSection.home, showGuide: false));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final publishedArabic =
        LocalizationScope.maybeOf(context)?.installed['ar']?.content ??
        const <String, dynamic>{};
    _religious.setEditorialUpdates(publishedArabic);
    final messages = _interfaceMessages;
    _quran.audio.setInterfaceMessages(messages);
    _religious.media.setInterfaceMessages(messages);
    _prayer?.setInterfaceMessages(messages);
    _reminders?.setInterfaceMessages(messages);
    _publishNextPrayerNotification();
    if (HomeWidgetBridge.available) {
      final appearance = AppearanceScope.of(context);
      if (appearance != _widgetAppearance) {
        _widgetAppearance?.removeListener(_publishHomeWidgets);
        _widgetAppearance = appearance..addListener(_publishHomeWidgets);
      }
      _publishHomeWidgets();
    }
    final next = AppExperienceScope.maybeOf(context);
    if (next != _experience) {
      if (_experience?.refreshCurrent == _refreshCurrent) {
        _experience?.refreshCurrent = null;
      }
      _experience?.unregister(_quran.audio);
      _experience?.unregister(_religious.media);
      _experience = next;
      next?.refreshCurrent = _refreshCurrent;
      next?.register(_quran.audio);
      next?.register(_religious.media);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _quran = widget.quranController ?? QuranController();
    _settingsSync = AccountSettingsSync(
      _quran.account,
      beforeRestore: () async {
        await _prayer?.flush();
        await _reminders?.settings.flush();
      },
      onRestored: _reloadSavedSettings,
    );
    _quran.audio.requestDownload = (tracks, current) async {
      if (!mounted) return false;
      return requestPlaybackDownload(
        Navigator.of(context, rootNavigator: true),
        _quran.audio.downloads,
        tracks,
        current,
      );
    };
    _nextPrayerNotification.start();
    _quran.addListener(_publishNextPrayerNotification);
    if (HomeWidgetBridge.available) {
      _quran.addListener(_publishHomeWidgets);
      _homeWidgets.start();
    }
    _appSession =
        (widget.appSessionFactory?.call(_quran.account) ??
              AppSession(_quran.account))
          ..addListener(_accountSessionChanged);
    _religious =
        (widget.religiousController ?? ReligiousController(quran: _quran))
          ..addListener(_applyPublishedContent);
    _armDailyCardClock();
    _assistant = AssistantController(_quran);
    if (_quran.repository == null) {
      _quran.load().then((_) {
        if (mounted) unawaited(_appSession.initialize());
        if (mounted && _religious.catalog == null) _religious.load();
        if (mounted) unawaited(_prepareReminders());
        if (mounted) unawaited(_nextPrayerNotification.openPending());
        if (mounted) _preparePublicPush();
        if (mounted) unawaited(_homeWidgets.openPending());
      });
    } else if (_religious.catalog == null) {
      unawaited(_appSession.initialize());
      _religious.load();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_prepareReminders());
        if (mounted) unawaited(_nextPrayerNotification.openPending());
        if (mounted) unawaited(_homeWidgets.openPending());
      });
      _preparePublicPush();
    } else {
      unawaited(_appSession.initialize());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_prepareReminders());
        if (mounted) unawaited(_nextPrayerNotification.openPending());
        if (mounted) unawaited(_homeWidgets.openPending());
      });
      _preparePublicPush();
    }
  }

  Future<ReminderController?> _prepareReminders() {
    if (_reminders != null) return Future.value(_reminders);
    return _preparingReminders ??= _loadReminders().whenComplete(
      () => _preparingReminders = null,
    );
  }

  void _preparePublicPush() {
    if (_quran.preferences == null) return;
    if (_accountPush == null) {
      final private = AccountPushController(
        _appSession,
        _quran.preferences!,
        onOpen: _openAccountNotification,
        onVoiceCall: (thread, call, owner, staff, callerName) {
          if (_incomingVoiceOpen) return;
          _incomingVoiceOpen = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            try {
              if (!mounted ||
                  !_appSession.verified ||
                  '${_appSession.profile?['id']}' != owner)
                return;
              await Navigator.of(context, rootNavigator: true).push<void>(
                MaterialPageRoute(
                  builder: (_) => AssociationIncomingVoicePage(
                    session: _appSession,
                    callId: call,
                    staff: staff,
                    callerName: callerName,
                  ),
                ),
              );
            } finally {
              _incomingVoiceOpen = false;
            }
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        },
        onForeground: (id, owner) {
          if (mounted && '${_appSession.profile?['id']}' == owner)
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('وصل إشعار جديد إلى حسابك'),
                action: SnackBarAction(
                  label: 'عرض',
                  onPressed: () => _openAccountNotification(id, owner),
                ),
              ),
            );
        },
      );
      _accountPush = private;
      unawaited(private.initialize());
    }
    if (_publicPush != null) return;
    final controller = PublicPushController(
      _quran.preferences!,
      onOtherOpen: (data) =>
          _accountPush?.openData(data) ?? Future<void>.value(),
      onOpen: () {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openFeature(AppFeature.messages);
        });
      },
    );
    _publicPush = controller;
    unawaited(controller.initialize());
  }

  void _openAccountNotification(int id, String owner) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_appSession.verified ||
          '${_appSession.profile?['id']}' != owner)
        return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              AssociationInboxPage(session: _appSession, notificationId: id),
        ),
      );
    });
  }

  Future<ReminderController?> _loadReminders() async {
    try {
      if (_quran.repository == null || _quran.preferences == null) return null;
      _preparePrayer();
      final activity = await _religious.activity;
      final catalog =
          _religious.initialAdhkarCatalog ??
          await AdhkarRepository.load(_quran.repository!);
      if (!mounted) return null;
      final reminders = ReminderController(
        activity,
        catalog,
        onOpen: _openReminder,
        prayer: _prayer,
      );
      reminders.setInterfaceMessages(_interfaceMessages);
      setState(() => _reminders = reminders);
      _applyPublishedContent();
      if (HomeWidgetBridge.available) {
        reminders.settings.addListener(_publishHomeWidgets);
      }
      reminders.settings.addListener(_publishNextPrayerNotification);
      await reminders.initialize();
      return mounted ? reminders : null;
    } catch (_) {
      /* Feature pages offer a retry when initialization fails. */
    }
    return null;
  }

  void _applyPublishedContent() {
    if (!mounted) return;
    final content = _religious.managedContent;
    final calendar = content?.calendarPolicy ?? const CalendarPolicy();
    _prayer?.setPublishedCorrections(
      prayers: calendar.prayers,
      hijri: calendar.hijri,
    );
    if (content != null &&
        (content.smartReminderIds != null ||
            content.controlsAdhkar ||
            content.floatingSnoozeMinutes != null)) {
      _reminders?.setPublishedContent(
        content.adhkar,
        content.smartReminderIds,
        controlsDailyGroups: content.controlsAdhkar,
        floatingSnoozeMinutes: content.floatingSnoozeMinutes,
      );
    } else {
      _reminders?.restoreBundledContent();
    }
  }

  Future<void> _openReminder(String route) async {
    if (!mounted) return;
    if (route.startsWith('adhkar-')) {
      Navigator.of(context).popUntil((page) => page.isFirst);
    }
    switch (route) {
      case 'messages':
        _openFeature(AppFeature.messages);
      case 'prayer':
        _openPrayer();
      case 'prayer-settings':
        _openPrayer(settings: true);
      case 'adhkar-morning':
      case 'adhkar-evening':
      case 'adhkar-sleep':
      case 'adhkar-after-prayer':
        await _openAdhkarGroup('daily:${route.substring('adhkar-'.length)}');
      case 'qibla':
        _selectSection(AppSection.qibla);
      case 'quran':
        _openQuran();
      case 'khatma':
        _openFeature(AppFeature.khatma, openCurrentPortion: true);
      case 'library':
        _selectSection(AppSection.more);
      case 'friday':
        _openFeature(AppFeature.friday);
      case 'settings':
        _openFeature(AppFeature.settings);
      default:
        _selectSection(AppSection.adhkar);
    }
  }

  void _openHomeWidget(String route) {
    if (!mounted) return;
    Navigator.of(context).popUntil((page) => page.isFirst);
    switch (route) {
      case 'quran-resume':
        _openQuran(resume: true);
      case 'adhkar-today':
        _openDailyAdhkar();
      case 'adhkar':
        _selectSection(AppSection.adhkar);
      case 'ramadan':
        _openFeature(AppFeature.ramadan);
      case 'prayer':
      case 'messages':
      case 'adhkar-morning':
      case 'adhkar-evening':
      case 'qibla':
      case 'quran':
        _openReminder(route);
    }
  }

  void _publishHomeWidgets() {
    final appearance = _widgetAppearance;
    final preferences = _quran.preferences;
    final prayer = _prayer;
    if (!mounted ||
        _quran.loading ||
        appearance == null ||
        preferences == null ||
        prayer == null) {
      return;
    }
    final account = _quran.account.profile;
    final scope = account == null ? 'guest' : 'account.${account['id']}';
    final settings = AppSettings(preferences, scope);
    final offset = prayer.appliedHijriOffset(settings);
    settings.dispose();
    final verse = _quran.lastVerse;
    _homeWidgets.publish(
      language: _interfaceMessages.code,
      scope: scope,
      surah: verse == null ? null : _quran.repository?.surah(verse.surah).name,
      page: _quran.lastPage ?? verse?.page,
      dayStart: appearance.dayStart,
      nightStart: appearance.nightStart,
      accentColor: appearance.color.seed.toARGB32(),
      hijriOffset: offset,
      prayer: prayer.scope == scope ? prayer.effectiveConfig : null,
      now: prayer.now,
    );
  }

  void _publishNextPrayerNotification() {
    final preferences = _quran.preferences;
    final prayer = _prayer;
    if (!mounted || _quran.loading || preferences == null || prayer == null) {
      return;
    }
    final profile = _quran.account.profile;
    final scope = profile == null ? 'guest' : 'account.${profile['id']}';
    final settings = AppSettings(preferences, scope);
    final offset = prayer.appliedHijriOffset(settings);
    settings.dispose();
    _nextPrayerNotification.publish(
      language: _interfaceMessages.code,
      scope: scope,
      hijriOffset: offset,
      prayer: prayer.scope == scope ? prayer.effectiveConfig : null,
      now: prayer.now,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      unawaited(_settingsSync.sync(force: true));
    }
    if (state != AppLifecycleState.resumed)
      _quran.audio.savePlayback(force: true);
    _dailyCardTimer?.cancel();
    _prayer?.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      _armDailyCardClock();
      _publishNextPrayerNotification();
      if (!_quran.loading) unawaited(_nextPrayerNotification.openPending());
      if (HomeWidgetBridge.available) {
        _publishHomeWidgets();
        if (!_quran.loading) unawaited(_homeWidgets.openPending());
      }
      setState(() {});
      unawaited(
        LocalizationScope.maybeOf(context)?.refreshArabic() ??
            Future<void>.value(),
      );
      unawaited(_refreshAssociationEligibilityOnResume());
      if (widget.religiousController == null)
        unawaited(_religious.refresh(silent: true));
      AppearanceScope.of(context).refreshTime();
      unawaited(_reminders?.reconcile(force: true) ?? Future.value());
      if (_publicPush?.wanted == true) unawaited(_publicPush!.reconcile());
    }
  }

  @override
  void dispose() {
    _settingsSync.dispose();
    _dailyCardTimer?.cancel();
    _quran.removeListener(_publishNextPrayerNotification);
    _prayer?.scheduleChanged.removeListener(_publishNextPrayerNotification);
    _reminders?.settings.removeListener(_publishNextPrayerNotification);
    _nextPrayerNotification.dispose();
    if (HomeWidgetBridge.available) {
      _quran.removeListener(_publishHomeWidgets);
      _prayer?.scheduleChanged.removeListener(_publishHomeWidgets);
      _reminders?.settings.removeListener(_publishHomeWidgets);
      _widgetAppearance?.removeListener(_publishHomeWidgets);
      _homeWidgets.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    _appSession.removeListener(_accountSessionChanged);
    _accountPush?.dispose();
    _appSession.dispose();
    _assistant.dispose();
    _publicPush?.dispose();
    _reminders?.dispose();
    _prayer?.dispose();
    if (_experience?.refreshCurrent == _refreshCurrent) {
      _experience?.refreshCurrent = null;
    }
    _experience?.unregister(_quran.audio);
    _experience?.unregister(_religious.media);
    _religious.removeListener(_applyPublishedContent);
    if (widget.religiousController == null) _religious.dispose();
    if (widget.quranController == null) _quran.dispose();
    super.dispose();
  }

  Future<void> _selectSection(
    AppSection section, {
    bool showGuide = true,
  }) async {
    if (showGuide &&
        section != _section &&
        [
          AppSection.quran,
          AppSection.adhkar,
          AppSection.qibla,
        ].contains(section)) {
      if (_guidePending) return;
      _guidePending = true;
      final feature = switch (section) {
        AppSection.quran => AppFeature.quran,
        AppSection.adhkar => AppFeature.adhkar,
        _ => AppFeature.qibla,
      };
      final proceed = await ensureSectionGuide(
        context,
        _quran.preferences,
        feature.name,
        feature.localizedTitle(context),
      );
      _guidePending = false;
      if (!mounted || !proceed) return;
    }
    if (section == AppSection.qibla) _preparePrayer();
    // The indexed Quran navigator keeps its reader open while another tab is
    // active. Retain its space requirement so returning cannot cover the page.
    _experience?.changeSurface(
      section == AppSection.quran
          ? 'quran'
          : section == AppSection.more && _religiousOpen
          ? 'religious'
          : section == AppSection.more
          ? 'more'
          : 'home-${section.index}',
    );
    setState(() {
      _section = section;
      _visited.add(section);
    });
    _experience?.setBottomBarVisible(
      !(section == AppSection.adhkar && _adhkarReading) &&
          !(section == AppSection.quran && _quranFullscreen),
    );
  }

  Future<void> _selectBottomDestination(int index) async {
    final section = AppSection.values[index];
    final readingNavigator = switch (_section) {
      AppSection.quran => _quranKey.currentState?.navigator.currentState,
      AppSection.more when _religiousOpen =>
        _religiousKey.currentState?.navigator.currentState,
      _ => null,
    };
    if (!await QuranReadingRoute.leaveCurrent(readingNavigator) || !mounted) {
      return;
    }
    if (section == _section) {
      if (section == AppSection.quran) {
        _quranKey.currentState?.navigator.currentState?.popUntil(
          (route) => route.isFirst,
        );
      } else if (section == AppSection.adhkar) {
        _adhkarKey.currentState?.showRoot();
      } else if (section == AppSection.more && _religiousOpen) {
        _religiousOpen = false;
      }
    }
    await _selectSection(section);
  }

  void _selectDestinationFromSettings(int index) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _selectBottomDestination(index);
  }

  Future<void> _refreshCurrent() async {
    await _quran.flushReading();
    await _religious.settle();
    await _reminders?.flush();
    await _quran.preferences?.reload();
    if (!mounted) return;
    _quran.refreshReading();
    _prayer?.reloadBackup();
    AppearanceScope.of(context).refreshTime();
    await _reminders?.reconcile();
    final activity = await _religious.activity;
    await activity.sync();
    if (_section == AppSection.more && _religiousOpen) {
      await _religious.refresh();
    } else {
      await _religious.refreshManagedContent(force: true);
    }
  }

  void _pushFeature(
    AppFeature feature,
    WidgetBuilder builder, {
    bool withBottomNavigation = false,
  }) {
    if (!_openFeatureRoutes.add(feature.routeName)) return;
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            settings: withBottomNavigation
                ? BottomNavigationRouteSettings(name: feature.routeName)
                : RouteSettings(name: feature.routeName),
            builder: (context) => SmartRemindersScope(
              load: _prepareReminders,
              child: builder(context),
            ),
          ),
        )
        .whenComplete(() => _openFeatureRoutes.remove(feature.routeName));
  }

  void _preparePrayer() {
    if (_prayer != null || _quran.preferences == null) return;
    _prayer = PrayerController(
      _quran.preferences!,
      scopeOf: () => _quran.account.profile == null
          ? 'guest'
          : 'account.${_quran.account.profile!['id']}',
      account: _quran.account,
      onCustomAdhanImported: () => unawaited(_settingsSync.sync(force: true)),
    );
    _prayer!.setInterfaceMessages(_interfaceMessages);
    _applyPublishedContent();
    _prayer!.scheduleChanged.addListener(_publishNextPrayerNotification);
    _publishNextPrayerNotification();
    if (HomeWidgetBridge.available) {
      _prayer!.scheduleChanged.addListener(_publishHomeWidgets);
      _publishHomeWidgets();
    }
    if (mounted) setState(() {});
    if (widget.offerPrayerLocation) unawaited(_offerPrayerLocation());
  }

  Future<void> _offerPrayerLocation() async {
    const key = 'startup.prayerLocationOffered.v1';
    final controller = _prayer!;
    final prefs = controller.preferences;
    final status = await controller.deviceStatus();
    if (!mounted ||
        status.isEmpty ||
        prefs.getBool(key) == true ||
        controller.config.location != null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('prayer.firstLocationTitle')),
        content: Text(context.tr('prayer.firstLocationBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('prayer.locationLater')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, 'manual'),
            child: Text(context.tr('prayer.chooseCity')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'device'),
            child: Text(context.tr('prayer.useDeviceLocation')),
          ),
        ],
      ),
    );
    await prefs.setBool(key, true);
    if (!mounted || choice == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PrayerSettingsPage(
          controller: controller,
          initialLocationChoice: choice,
        ),
      ),
    );
  }

  Future<void> _beforePrayerAudio() async {
    await _quran.audio.stop();
    await _religious.media.stop();
  }

  InterfaceMessages get _interfaceMessages =>
      LocalizationScope.maybeOf(context)?.messages ??
      InterfaceMessages.bundled(Localizations.localeOf(context).languageCode);

  Future<bool> _enablePrayerReminders() async {
    final reminders = await _prepareReminders();
    if (reminders == null) return false;
    await reminders.settings.set('enabled', true);
    await reminders.reconcile();
    return reminders.settings.error == null &&
        reminders.settings.flag('enabled');
  }

  Future<void> _openHomeSearch({String initialQuery = ''}) async {
    final result = await Navigator.push<Object>(
      context,
      MaterialPageRoute(
        builder: (_) => _HomeSearchPage(
          quran: _quran,
          religious: _religious,
          initialQuery: initialQuery,
        ),
      ),
    );
    if (mounted && result != null) _openSearchResult(result);
  }

  void _openSearchResult(Object result) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (result is AppFeature) {
      _openFeature(result);
    } else if (result is _SettingSearchResult) {
      if (result.adhkarDisplay) {
        unawaited(openAdhkarDisplaySettings(context, _religious));
      } else if (result.kind case final kind?) {
        _settingsPage().openSection(
          context,
          kind,
          reminderGroup: result.reminderGroup,
        );
      } else {
        _openLanguageSettings();
      }
    } else if (result is ReligiousCategory) {
      _openReligious(result.id);
    } else if (result is _AdhkarSearchResult) {
      unawaited(_openAdhkarGroup(result.group));
    } else if (result is HomeArticle) {
      openHomeArticle(context, result);
    } else if (result is QuranVerse) {
      _selectSection(AppSection.quran);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _quranKey.currentState?.openReader(result);
      });
    } else if (result is ReligiousItem) {
      _openReligious(
        result.categories
                .where((id) => _religious.catalog!.byCategory.containsKey(id))
                .firstOrNull ??
            'prophetic-duas',
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _religiousKey.currentState?.openItem(result);
      });
    }
  }

  SettingsPage _settingsPage({VoidCallback? closeSettings}) => SettingsPage(
    section: _section,
    onDestinationSelected: _selectDestinationFromSettings,
    reminders: _reminders,
    loadReminders: _prepareReminders,
    onPrayerSettings: () {
      closeSettings?.call();
      _openPrayer(settings: true);
    },
    onQuranSettings: () {
      closeSettings?.call();
      _openQuranSettings();
    },
    onQuranAccount: _openAccount,
    onQuranDownloads: () {
      closeSettings?.call();
      _openQuranDownloads();
    },
  );

  void _openLanguageSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const BottomNavigationRouteSettings(name: '/settings/language'),
      builder: (_) => Scaffold(
        body: const LanguagePage(),
        bottomNavigationBar: AppBottomNavigation(
          section: _section,
          onSelected: _selectDestinationFromSettings,
        ),
      ),
    ),
  );

  void _openHomeArticles() {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HomeArticlesPage(controller: _religious),
      ),
    );
  }

  String get _dailyVerseKey {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return _religious.managedContent?.daily
                .where((row) => row['date'] == date && row['published'] == true)
                .firstOrNull?['verse_key']
            as String? ??
        '65:4';
  }

  void _openDailyTafsir() async {
    final verse = _quran.repository?.byKey[_dailyVerseKey];
    if (verse == null) return;
    await _openQuran();
    if (!mounted || _section != AppSection.quran) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _quranKey.currentState?.openExplanation(verse: verse);
      }
    });
  }

  void _openPrayer({bool settings = false}) {
    _preparePrayer();
    final c = _prayer;
    if (c == null) return;
    if (!settings && c.config.location == null) unawaited(c.locate());
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => settings
            ? PrayerAdhanSettingsPage(
                controller: c,
                onOpenRoute: _openReminder,
                beforeAudio: _beforePrayerAudio,
                enableReminders: _enablePrayerReminders,
              )
            : PrayerPage(
                controller: c,
                onOpenRoute: _openReminder,
                beforeAudio: _beforePrayerAudio,
                enableReminders: _enablePrayerReminders,
              ),
      ),
    );
  }

  Future<void> _openQuran({bool resume = false}) async {
    await _selectSection(AppSection.quran);
    if (!mounted || _section != AppSection.quran) return;
    if (resume) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _quranKey.currentState?.openLastReading();
      });
    }
  }

  void _openDailyAdhkar() =>
      unawaited(_openAdhkarGroup(AppearanceScope.of(context).dailyAdhkarGroup));

  Future<void> _openAdhkarGroup(String group) async {
    await _selectSection(AppSection.adhkar);
    if (!mounted || _section != AppSection.adhkar) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final host = _adhkarKey.currentState;
      host?.navigator.currentState?.popUntil((route) => route.isFirst);
      unawaited(host?.openGroup(group) ?? Future.value());
    });
  }

  void _openReligious(String category) {
    if (!_religiousOpen) _religiousOrigin = _section;
    _experience?.changeSurface('religious');
    if (_religiousOpen && _religiousKey.currentState != null) {
      _religiousKey.currentState!.openCategory(category);
    }
    setState(() {
      _religiousInitialCategory = category;
      _religiousOpen = true;
      _section = AppSection.more;
      _visited.add(AppSection.more);
    });
  }

  void _openQuranSettings() async {
    await _openQuran();
    if (!mounted || _section != AppSection.quran) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _quranKey.currentState?.openSettings();
    });
  }

  void _openAccount() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(body: SafeArea(child: _accountHub())),
      ),
    );
  }

  Widget _accountHub() => AccountHubPage(
    controller: _religious,
    appSession: _appSession,
    onOpenAdmin: _openAdmin,
    onReturnToHaq: _returnFromAssociation,
    accountPush: _accountPush,
    beforeBackup: () async {
      await _reminders?.settings.flush();
      await _prayer?.flush();
    },
    onRestored: _reloadSavedSettings,
  );

  Future<void> _reloadSavedSettings() async {
    if (!mounted) return;
    AppearanceScope.of(context).reloadSavedPreferences();
    _quran.audio.reloadSavedPreferences();
    await LocalizationScope.maybeOf(context)?.reloadSavedLanguages();
    if (!mounted) return;
    if (_reminders case final reminders?) {
      await reminders.reloadBackup();
    } else {
      _prayer?.reloadBackup();
    }
  }

  void _openQuranDownloads() async {
    await _openQuran();
    if (!mounted || _section != AppSection.quran) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _quranKey.currentState?.openDownloads();
    });
  }

  void _openFeature(
    AppFeature feature, {
    bool openCurrentPortion = false,
  }) async {
    if (_guidePending) return;
    if (![
      AppFeature.settings,
      AppFeature.appearance,
      AppFeature.smartReminders,
      AppFeature.quran,
      AppFeature.adhkar,
      AppFeature.qibla,
    ].contains(feature)) {
      _guidePending = true;
      final proceed = await ensureSectionGuide(
        context,
        _quran.preferences,
        feature.name,
        feature.localizedTitle(context),
      );
      _guidePending = false;
      if (!mounted || !proceed) return;
    }
    switch (feature) {
      case AppFeature.assistant:
      case AppFeature.subscription:
        _pushFeature(
          feature,
          (_) => AssistantPage(
            religious: _religious,
            controller: _assistant,
            subscription: feature == AppFeature.subscription,
          ),
        );
      case AppFeature.circles:
      case AppFeature.duaTogether:
      case AppFeature.messages:
      case AppFeature.stories:
        _pushFeature(
          feature,
          (_) => CommunityPage(
            religious: _religious,
            push: _publicPush,
            section: switch (feature) {
              AppFeature.circles => CommunitySection.circles,
              AppFeature.duaTogether => CommunitySection.prayers,
              AppFeature.messages => CommunitySection.messages,
              _ => CommunitySection.stories,
            },
          ),
        );
      case AppFeature.sakinah:
        _pushFeature(feature, (_) => SakinahPage(controller: _religious));
      case AppFeature.khatma:
      case AppFeature.habits:
      case AppFeature.statistics:
        _pushFeature(
          feature,
          (_) => ProgressPage(
            controller: _religious,
            reminders: _reminders,
            loadReminders: _prepareReminders,
            openCurrentPortion: openCurrentPortion,
            section: switch (feature) {
              AppFeature.khatma => ProgressSection.khatma,
              AppFeature.habits => ProgressSection.habits,
              _ => ProgressSection.statistics,
            },
          ),
        );
      case AppFeature.tasbih:
        _pushFeature(feature, (_) => TasbihPage(controller: _religious));
      case AppFeature.quran:
        _openQuran();
      case AppFeature.adhkar:
        _selectSection(AppSection.adhkar);
      case AppFeature.personalAdhkar when _section != AppSection.adhkar:
        await _selectSection(AppSection.adhkar, showGuide: false);
        if (!mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _adhkarKey.currentState?.openPersonal();
        });
      case AppFeature.qibla:
        _selectSection(AppSection.qibla);
      case AppFeature.mosques:
        _preparePrayer();
        if (_prayer != null) {
          _pushFeature(feature, (_) => MosquesPage(controller: _prayer!));
        }
      case AppFeature.importantDays:
        _preparePrayer();
        _pushFeature(feature, (_) => ImportantDaysPage(prayer: _prayer));
      case AppFeature.settings:
        _pushFeature(
          feature,
          (routeContext) => _settingsPage(
            closeSettings: () => Navigator.of(routeContext).pop(),
          ),
          withBottomNavigation: true,
        );
      case AppFeature.smartReminders:
        final reminders = await _prepareReminders();
        if (!mounted) return;
        _pushFeature(
          feature,
          (_) => SettingsDetailPage(
            kind: SettingKind.notifications,
            reminders: reminders,
          ),
        );
      case AppFeature.appearance:
        _pushFeature(
          feature,
          (_) => SettingsDetailPage(
            kind: SettingKind.appearance,
            section: _section,
            onDestinationSelected: _selectDestinationFromSettings,
          ),
          withBottomNavigation: true,
        );
      default:
        if (feature.category != null) {
          if (_section == AppSection.adhkar) {
            _pushFeature(
              feature,
              (routeContext) => Directionality(
                textDirection: Directionality.of(routeContext),
                child: Scaffold(
                  body: ReligiousHost(
                    controller: _religious,
                    initialCategory: feature.category,
                    initialCategoryAsRoot: true,
                    onClose: () => Navigator.of(routeContext).pop(),
                  ),
                ),
              ),
            );
          } else {
            _openReligious(feature.category!);
          }
        } else {
          _pushFeature(
            feature,
            (_) => FeaturePreparationPage(feature: feature),
          );
        }
    }
  }

  Widget _buildHome() => CustomScrollView(
    key: const PageStorageKey('home-feed'),
    slivers: [
      SliverToBoxAdapter(
        child: ListenableBuilder(
          listenable: _quran.account,
          builder: (context, _) => _HeroHeader(
            name:
                (_quran.account.profile?['name'] as String?)
                        ?.trim()
                        .isNotEmpty ==
                    true
                ? (_quran.account.profile!['name'] as String).trim()
                : context.homeLabel('ضيف حق'),
            accountPhotoUrl: (_quran.account.profile?['photo_url'] as String?)
                ?.trim(),
            onAccount: _openAccount,
            onLanguage: _openLanguageSettings,
            onSearch: _openHomeSearch,
            onNotifications: () => _openFeature(AppFeature.messages),
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 116),
        sliver: SliverList(
          delegate: SliverChildListDelegate.fixed([
            PrayerCard(
              controller: _prayer,
              onTap: _openPrayer,
              onPrayerTap: (_) => _openPrayer(),
              active: _section == AppSection.home,
              onQiblaTap: () => _selectSection(AppSection.qibla),
            ),
            SizedBox(height: 10),
            QuickServices(
              onHadithTap: () => _openFeature(AppFeature.hadith),
              onAdhkarTap: () => _selectSection(AppSection.adhkar),
              onKhatmaTap: () => _openFeature(AppFeature.khatma),
              onTasbihTap: () => _openFeature(AppFeature.tasbih),
              onFeelingsTap: () => _openFeature(AppFeature.feelings),
              onSakinahTap: () => _openFeature(AppFeature.sakinah),
              onQuranTap: () => _openQuran(),
              onMoreTap: () => _selectSection(AppSection.more),
            ),
            SizedBox(height: 12),
            DhikrCard(onTap: _openDailyAdhkar),
            SizedBox(height: 8),
            ReadingCard(
              controller: _quran,
              onContinue: () => _openQuran(resume: true),
            ),
            SizedBox(height: 8),
            ListenableBuilder(
              listenable: _religious,
              builder: (context, _) => DailyVerseCard(
                onTafsir: _openDailyTafsir,
                selectedVerse: _dailyVerseKey == '65:4'
                    ? null
                    : _quran.repository?.byKey[_dailyVerseKey],
                surahName: _quran.repository
                    ?.surah(int.parse(_dailyVerseKey.split(':').first))
                    .name,
              ),
            ),
            SizedBox(height: 12),
            SectionHeader(
              title: context.homeLabel('رحلتك اليوم'),
              action: context.homeLabel('عرض الكل'),
              onTap: () => _openFeature(AppFeature.statistics),
            ),
            SizedBox(height: 8),
            JourneyCards(controller: _religious, onFeature: _openFeature),
            SizedBox(height: 12),
            FridayCard(onTap: () => _openReligious('friday')),
            SizedBox(height: 12),
            SectionHeader(
              title: context.homeLabel('مقالات ومعلومات'),
              action: context.homeLabel('عرض الكل'),
              onTap: _openHomeArticles,
            ),
            SizedBox(height: 8),
            ListenableBuilder(
              listenable: _religious,
              builder: (context, _) => ArticlesRow(
                articles: _religious.articles,
                onOpen: (article) => openHomeArticle(context, article),
              ),
            ),
          ]),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final religiousHandlesBack = _section == AppSection.more && _religiousOpen;
    return Directionality(
      textDirection:
          LocalizationScope.maybeOf(context)?.language.direction ??
          TextDirection.rtl,
      child: PopScope<Object?>(
        canPop:
            _section == AppSection.home ||
            _section == AppSection.quran ||
            _section == AppSection.adhkar ||
            religiousHandlesBack,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop &&
              !religiousHandlesBack &&
              _section != AppSection.quran &&
              _section != AppSection.adhkar &&
              _section != AppSection.home) {
            _selectSection(AppSection.home);
          }
        },
        child: Scaffold(
          body: IndexedStack(
            index: _section.index,
            children: [
              _buildHome(),
              TickerMode(
                enabled: _section == AppSection.quran,
                child: QuranHost(
                  key: _quranKey,
                  controller: _quran,
                  accountBuilder: _accountHub,
                  active: _section == AppSection.quran,
                  onExit: () => _selectSection(AppSection.home),
                  onFullscreenChanged: (value) {
                    if (_section == AppSection.quran) {
                      _experience?.setBottomBarVisible(!value);
                    }
                    if (mounted && value != _quranFullscreen) {
                      setState(() => _quranFullscreen = value);
                    }
                  },
                ),
              ),
              _visited.contains(AppSection.adhkar)
                  ? SmartRemindersScope(
                      load: _prepareReminders,
                      child: AdhkarSectionPage(
                        key: _adhkarKey,
                        onReadingChanged: (value) {
                          if (mounted && value != _adhkarReading) {
                            _experience?.setBottomBarVisible(
                              !(_section == AppSection.adhkar && value) &&
                                  !(_section == AppSection.quran &&
                                      _quranFullscreen),
                            );
                            setState(() => _adhkarReading = value);
                          }
                        },
                        controller: _religious,
                        onFeature: _openFeature,
                        active: _section == AppSection.adhkar,
                        onExit: () => _selectSection(AppSection.home),
                      ),
                    )
                  : const SizedBox.shrink(),
              _visited.contains(AppSection.qibla)
                  ? _prayer != null
                        ? QiblaPage(
                            controller: _prayer!,
                            onOpenRoute: _openReminder,
                            active: _section == AppSection.qibla,
                            beforeAudio: _beforePrayerAudio,
                            enableReminders: _enablePrayerReminders,
                          )
                        : const FeaturePreparationPage(
                            feature: AppFeature.qibla,
                            embedded: true,
                          )
                  : const SizedBox.shrink(),
              !_visited.contains(AppSection.more)
                  ? const SizedBox.shrink()
                  : _religiousOpen
                  ? TickerMode(
                      enabled: _section == AppSection.more,
                      child: ReligiousHost(
                        key: _religiousKey,
                        controller: _religious,
                        active: _section == AppSection.more,
                        initialCategory: _religiousInitialCategory,
                        initialCategoryAsRoot: true,
                        onClose: () {
                          _experience?.changeSurface('more');
                          setState(() => _religiousOpen = false);
                          _selectSection(_religiousOrigin);
                        },
                      ),
                    )
                  : MorePage(
                      onFeature: _openFeature,
                      searchResults: (query, features) => _AppSearchResults(
                        query: query,
                        quran: _quran,
                        religious: _religious,
                        directoryFeatures: features,
                        onSelected: _openSearchResult,
                      ),
                    ),
            ],
          ),
          extendBody: true,
          bottomNavigationBar:
              (_quranFullscreen && _section == AppSection.quran) ||
                  (_adhkarReading && _section == AppSection.adhkar)
              ? null
              : AppBottomNavigation(
                  section: _section,
                  onSelected: _selectBottomDestination,
                ),
        ),
      ),
    );
  }
}

class SocialMediaSection extends StatelessWidget {
  const SocialMediaSection({super.key});

  static Future<void> shareApp(BuildContext context) => chooseContentShare(
    context,
    ShareCardContent.message(
      context.homeLabel('شارك الخير مع من تحب عبر تطبيق حق'),
      heading: 'تطبيق حق',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.homeLabel('تواصل معنا'),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 5),
        Text(
          context.homeLabel('تابع حسابات حق وشارك الخير مع من تحب'),
          style: TextStyle(color: AppPalette.of(context).muted, fontSize: 13),
        ),
        SizedBox(height: 14),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: palette.dark ? Colors.white10 : Color(0xFFE8EDF0),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _SocialButton(
                label: context.homeLabel('فيسبوك'),
                child: Text(
                  'f',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
                ),
              ),
              _SocialButton(
                label: context.homeLabel('إنستغرام'),
                child: Icon(Icons.camera_alt_outlined, size: 29),
              ),
              _SocialButton(
                label: context.homeLabel('يوتيوب'),
                child: Icon(Icons.play_arrow_rounded, size: 34),
              ),
              _SocialButton(
                label: context.homeLabel('مشاركة'),
                onTap: () => shareApp(context),
                child: Icon(Icons.share_outlined, size: 28),
              ),
            ],
          ),
        ),
        SizedBox(height: 12),
        Material(
          color: appAccent(context, AppColors.teal),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: () => shareApp(context),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 17),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Color(0x22FFFFFF),
                    child: Icon(Icons.verified_outlined, color: Colors.white),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.homeLabel('شارك تطبيق حق'),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          context.homeLabel('ساهم في نشر الخير'),
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        context.homeLabel('مشاركة'),
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.child, this.onTap});
  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkWell(
      onTap: onTap ?? () {},
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: appAccent(
                  context,
                  AppColors.teal,
                ).withValues(alpha: .11),
                shape: BoxShape.circle,
              ),
              child: IconTheme(
                data: IconThemeData(color: appAccent(context, AppColors.teal)),
                child: DefaultTextStyle(
                  style: TextStyle(color: appAccent(context, AppColors.teal)),
                  child: child,
                ),
              ),
            ),
            SizedBox(height: 7),
            Text(label, style: TextStyle(fontSize: 11)),
          ],
        ),
      ),
    ),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    required this.action,
    this.onTap,
  });
  final VoidCallback? onTap;
  final String title;
  final String action;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(
            title,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            action,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: appAccent(context, AppColors.teal),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Icon(
          Directionality.of(context) == TextDirection.rtl
              ? Icons.chevron_left
              : Icons.chevron_right,
          color: appAccent(context, AppColors.teal),
          textDirection: TextDirection.ltr,
        ),
      ],
    ),
  );
}
