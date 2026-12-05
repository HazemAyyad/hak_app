import 'dhikr_tap_selection.dart';
import '../../../app_loading.dart';
import 'dart:async';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../../../core/presentation/reading_duration_badge.dart';
import '../../settings/presentation/smart_reminders_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/device/haq_vibration.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import '../../../core/localization/content_presentation.dart';
import 'adhkar_labels.dart';
import '../../sharing/share_card.dart';

import '../../../app_appearance.dart';
import '../../../settings_pages.dart';
import '../../../navigation/feature_routes.dart';
import '../../../navigation/more_page.dart';
import '../../quran/data/quran_audio_models.dart';
import '../../quran/data/quran_repository.dart';
import '../../quran/presentation/quran_audio_widgets.dart';
import '../../religious_activity/data/activity_controller.dart';
import '../../religious_activity/data/activity_models.dart';
import '../../religious_activity/data/activity_store.dart'
    show religiousActivityScope;
import '../../religious_content/data/religious_controller.dart';
import '../data/adhkar_repository.dart';
import '../data/adhkar_progress.dart';
import '../data/adhkar_session_controller.dart';
import '../data/adhkar_volume_controls.dart';
import '../data/adhkar_preferences.dart';
import '../data/personal_adhkar.dart';

part 'adhkar_reader.dart';
part 'adhkar_focus_reader.dart';
part 'adhkar_display_settings.dart';
part 'personal_adhkar_page.dart';
part 'adhkar_empty_group.dart';

class AdhkarSectionPage extends StatefulWidget {
  const AdhkarSectionPage({
    super.key,
    required this.controller,
    required this.onFeature,
    required this.onExit,
    this.active = true,
    this.initialRepository,
    this.onReadingChanged,
  });
  final ReligiousController controller;
  final ValueChanged<AppFeature> onFeature;
  final VoidCallback onExit;
  final bool active;
  final AdhkarRepository? initialRepository;
  final ValueChanged<bool>? onReadingChanged;
  @override
  State<AdhkarSectionPage> createState() => AdhkarSectionPageState();
}

class AdhkarSectionPageState extends State<AdhkarSectionPage> {
  final navigator = GlobalKey<NavigatorState>();
  final routes = RouteObserver<ModalRoute<dynamic>>();
  final visible = ValueNotifier(true);
  Future<AdhkarRepository>? _source;
  Future<AdhkarRepository>? _managedSource;
  AdhkarRepository? _managedRepository;
  bool _working = false;
  DialogRoute<bool>? _resumePrompt;
  int _preparation = 0;
  final _sessions = <AdhkarSessionController>{};
  ReligiousActivityController? _activity;
  String? _activityScope;
  void _bindActivity(ReligiousActivityController value) {
    if (identical(_activity, value)) return;
    _activity?.removeListener(_accountChanged);
    _activity = value;
    _activityScope = value.scope;
    value.addListener(_accountChanged);
  }

  void _accountChanged() {
    if (!mounted || _activity?.scope == _activityScope) return;
    _activityScope = _activity?.scope;
    _preparation++;
    setState(() => _working = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) navigator.currentState?.popUntil((route) => route.isFirst);
    });
  }

  Future<AdhkarRepository> get source {
    final initial =
        widget.initialRepository ?? widget.controller.initialAdhkarCatalog;
    final managed = widget.controller.managedContent?.adhkar;
    if (initial == null && managed != null) {
      // Resume and progress notifications must reuse the completed request.
      // Only a new published snapshot needs another merged repository.
      if (!identical(_managedRepository, managed) || _managedSource == null) {
        _managedRepository = managed;
        _managedSource = (_source ??= AdhkarRepository.load(
          widget.controller.quran.repository!,
        )).then((bundled) => managed.withBundledBenefits(bundled));
      }
      return _managedSource!;
    }
    _managedRepository = null;
    _managedSource = null;
    return _source ??= initial != null
        ? Future.value(initial)
        : AdhkarRepository.load(widget.controller.quran.repository!);
  }

  @override
  void initState() {
    super.initState();
    visible.value = widget.active;
  }

  @override
  void didUpdateWidget(covariant AdhkarSectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    visible.value = widget.active;
    if (oldWidget.active && !widget.active) {
      _preparation++;
      _working = false;
      final prompt = _resumePrompt;
      if (prompt != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          prompt.navigator?.removeRoute(prompt);
        });
      }
    }
  }

  void showRoot() {
    _preparation++;
    if (_working) setState(() => _working = false);
    navigator.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  void dispose() {
    _activity?.removeListener(_accountChanged);
    for (final session in _sessions) {
      session.dispose();
    }
    _sessions.clear();
    visible.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.adhkarLabel(text))));
    }
  }

  Future<void> _prepare(
    Future<void> Function(AdhkarRepository, ReligiousActivityController) action,
  ) async {
    if (_working || _resumePrompt != null) return;
    final preparation = ++_preparation;
    setState(() => _working = true);
    try {
      final repository = await source;
      final activity = await widget.controller.activity;
      if (!mounted || !widget.active || preparation != _preparation) return;
      _bindActivity(activity);
      await action(repository, activity);
    } catch (_) {
      _message('تعذّر فتح الأذكار؛ بياناتك محفوظة، أعد المحاولة');
    } finally {
      if (mounted && _working && preparation == _preparation) {
        setState(() => _working = false);
      }
    }
  }

  Future<bool?> _chooseResume(AdhkarSessionController session) async {
    final total = session.session.targets.values.fold<int>(
      0,
      (sum, n) => sum + n,
    );
    final read =
        total -
        session.session.targets.keys.fold<int>(
          0,
          (sum, id) => sum + session.remaining(id),
        );
    final route = DialogRoute<bool>(
      context: navigator.currentState!.overlay!.context,
      builder: (context) => AlertDialog(
        key: const ValueKey('adhkar-resume-dialog'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(session.group.displayTitle(context)),
        content: Text(
          context.tr(
            'adhkar.resumePrompt',
            fallback:
                'أنجزت {read} من {total}. هل تريد المتابعة أم تصفير العدادات؟',
            args: {
              'read': adhkarNumber(context, read),
              'total': adhkarNumber(context, total),
            },
          ),
          style: const TextStyle(height: 1.8),
        ),
        actions: [
          TextButton(
            key: const ValueKey('adhkar-resume-reset'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('adhkar.resetCounters', fallback: 'تصفير')),
          ),
          FilledButton(
            key: const ValueKey('adhkar-resume-continue'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              context.tr('adhkar.continueReading', fallback: 'متابعة'),
            ),
          ),
        ],
      ),
    );
    _resumePrompt = route;
    try {
      return await navigator.currentState!.push(route);
    } finally {
      if (identical(_resumePrompt, route)) _resumePrompt = null;
    }
  }

  Future<void> openGroup(String id, {bool promptOnResume = true}) =>
      _prepare((repository, activity) async {
        if (_sessions.any((session) => session.group.id == id)) return;
        final scope = activity.scope;
        final library = await repository.library(activity.store, scope);
        if (!mounted || !widget.active || activity.scope != scope) return;
        final group = library.groups.where((g) => g.id == id).firstOrNull;
        if (group == null) {
          _message('هذه المجموعة غير متاحة حاليًا');
          return;
        }
        if (group.itemIds.isEmpty) {
          setState(() => _working = false);
          await navigator.currentState?.push(
            MaterialPageRoute<void>(
              builder: (_) => _EmptyDhikrGroup(
                host: this,
                repository: repository,
                activity: activity,
                group: group,
                library: library,
                owner: scope,
              ),
            ),
          );
          return;
        }
        final session = await AdhkarSessionController.open(
          activity: activity,
          group: group,
          library: library,
          catalogVersion: repository.version,
        );
        if (!mounted || !widget.active || activity.scope != scope) {
          session.dispose();
          return;
        }
        setState(() => _working = false);
        _sessions.add(session);
        var reading = false;
        try {
          if (promptOnResume && session.progress > 0) {
            final preparation = _preparation;
            final resume = await _chooseResume(session);
            if (!mounted ||
                !widget.active ||
                activity.scope != scope ||
                preparation != _preparation ||
                !session.available ||
                resume == null) {
              return;
            }
            if (!resume) await session.restart();
            if (!mounted ||
                !widget.active ||
                activity.scope != scope ||
                !session.available ||
                session.error != null) {
              if (mounted && activity.scope == scope && session.error != null) {
                _message(session.error!);
              }
              return;
            }
          }
          reading = true;
          widget.onReadingChanged?.call(true);
          await navigator.currentState?.push(
            MaterialPageRoute<void>(
              settings: RouteSettings(name: '/adhkar/read/$id'),
              builder: (_) => _AdhkarReader(host: this, controller: session),
            ),
          );
        } finally {
          if (mounted && reading) widget.onReadingChanged?.call(false);
          if (_sessions.remove(session)) {
            await session.flush();
            session.dispose();
          }
        }
      });
  Future<void> openPersonal() => _prepare((repository, activity) async {
    setState(() => _working = false);
    await navigator.currentState?.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/adhkar/personal'),
        builder: (_) => _PersonalAdhkarPage(
          host: this,
          repository: repository,
          activity: activity,
        ),
      ),
    );
  });
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        Directionality.of(context),
    child: Stack(
      children: [
        NavigatorPopHandler<void>(
          enabled: widget.active,
          onPopWithResult: (_) => navigator.currentState?.maybePop(),
          child: Navigator(
            key: navigator,
            observers: [routes],
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => PopScope<Object?>(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop && widget.active) widget.onExit();
                },
                child: _AdhkarIndex(host: this),
              ),
            ),
          ),
        ),
        if (_working)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black26,
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    ),
  );
}

class _AdhkarIndex extends StatefulWidget {
  const _AdhkarIndex({required this.host});
  final AdhkarSectionPageState host;
  @override
  State<_AdhkarIndex> createState() => _AdhkarIndexState();
}

class _AdhkarIndexState extends State<_AdhkarIndex> {
  String query = '';
  AdhkarProgress? progress;
  String? progressError;
  @override
  void initState() {
    super.initState();
    unawaited(_loadProgress());
  }

  Future<void> _loadProgress() async {
    try {
      final source = await widget.host.source;
      final activity = await widget.host.widget.controller.activity;
      if (!mounted) return;
      widget.host._bindActivity(activity);
      progress?.removeListener(_changed);
      progress?.dispose();
      progress = AdhkarProgress(activity, source)..addListener(_changed);
      await progress!.refresh();
      if (mounted) setState(() => progressError = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => progressError = context.adhkarLabel(
            'تعذّر تحميل تقدّم اليوم؛ اضغط لإعادة المحاولة',
          ),
        );
      }
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    progress?.removeListener(_changed);
    progress?.dispose();
    super.dispose();
  }

  Future<void> _showOptions() async {
    final host = widget.host;
    if (!mounted || !host.widget.active) return;
    final action = await _showAdhkarSettingsMenu(context, rootNavigator: true);
    if (!mounted || !host.widget.active || action == null) return;
    if (action != _AdhkarSettingsAction.display) {
      await _openAdhkarReminderSettings(
        context,
        host.widget.controller,
        action,
      );
      return;
    }
    final quran = host.widget.controller.quran;
    String currentScope() =>
        religiousActivityScope(quran.account.profile?['id'].toString());
    final scope = currentScope(), preferences = quran.preferences!;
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

  Future<void> _showSearch() => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      content: TextFormField(
        key: const ValueKey('adhkar-search'),
        initialValue: query,
        autofocus: true,
        onChanged: (value) => setState(() => query = value),
        decoration: _input(
          dialog,
          dialog.adhkarLabel('ابحث في مجموعات الأذكار...'),
          icon: Icons.search,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(dialog.adhkarLabel('تم')),
        ),
      ],
    ),
  );

  Future<void> _showLibrary() async {
    final host = widget.host;
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (id, key, icon, label) in [
              (
                'personal',
                'adhkar-personal',
                Icons.edit_note,
                'أذكاري الشخصية',
              ),
              (
                'saved',
                'adhkar-saved',
                Icons.favorite_border,
                'الأذكار المحفوظة',
              ),
              (
                'legacy',
                'adhkar-personalAdhkar',
                Icons.bookmarks_outlined,
                'المواد المحفوظة سابقًا',
              ),
            ])
              ListTile(
                key: ValueKey(key),
                leading: Icon(icon),
                title: Text(sheet.adhkarLabel(label)),
                onTap: () => Navigator.pop(sheet, id),
              ),
          ],
        ),
      ),
    );
    if (!mounted || !host.widget.active) return;
    switch (action) {
      case 'personal':
        await host.openPersonal();
      case 'saved':
        await host.openGroup('group:${AdhkarRepository.savedGroupId}');
      case 'legacy':
        host.widget.onFeature(AppFeature.personalAdhkar);
    }
  }

  Widget _todaySection(BuildContext context, List<DhikrGroup> groups) {
    final colors = AppPalette.of(context);
    final daily = [
      for (final id in ['daily:morning', 'daily:evening', 'daily:sleep'])
        for (final group in groups)
          if (group.id == id) group,
    ];
    if (daily.isEmpty) return const SizedBox.shrink();
    final done = daily.where((group) {
      final p = progress?.groups[group.id];
      return p != null && p.total > 0 && p.completed == p.total;
    }).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _card(
        context,
        key: const ValueKey('adhkar-today'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('adhkar.today'),
                    style: TextStyle(
                      color: colors.heading,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  context.tr(
                    'adhkar.todayProgress',
                    args: {
                      'completed': adhkarNumber(context, done),
                      'total': adhkarNumber(context, daily.length),
                    },
                  ),
                  style: TextStyle(
                    color: colors.tealHeading,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final group in daily)
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: group.displayTitle(context),
                      child: InkWell(
                        key: ValueKey('today-${group.id}'),
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => widget.host.openGroup(group.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 4,
                          ),
                          child: Column(
                            children: [
                              SizedBox.square(
                                dimension: 42,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned.fill(
                                      child: CircularProgressIndicator(
                                        key: ValueKey(
                                          'today-progress-${group.id}',
                                        ),
                                        value:
                                            progress
                                                ?.groups[group.id]
                                                ?.fraction ??
                                            0,
                                        strokeWidth: 3,
                                        color: colors.tealHeading,
                                        backgroundColor: colors.border,
                                      ),
                                    ),
                                    Icon(
                                      group.id == 'daily:evening'
                                          ? Icons.wb_twilight
                                          : _groupIcon(group.icon),
                                      size: 22,
                                      color: colors.tealHeading,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                group.displayTitle(context),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.heading,
                                  fontSize: 13,
                                  height: 1.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupTile(BuildContext context, DhikrGroup group) {
    final colors = AppPalette.of(context);
    final summary = progress?.groups[group.id];
    return _card(
      context,
      key: ValueKey(group.id),
      onTap: () => widget.host.openGroup(group.id),
      padding: const EdgeInsets.all(adhkarTilePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: adhkarTileGap,
        children: [
          Row(
            children: [
              Icon(
                _groupIcon(group.icon),
                color: colors.gold,
                size: adhkarTileIconSize,
              ),
              const SizedBox(width: adhkarTileGap),
              Expanded(
                child: Text(
                  group.displayTitle(context),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: adhkarTileTitleStyle.copyWith(color: colors.heading),
                ),
              ),
            ],
          ),
          if (summary != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                key: ValueKey('progress-bar-${group.id}'),
                value: summary.fraction,
                minHeight: adhkarTileProgressHeight,
                color: colors.tealHeading,
                backgroundColor: colors.border,
              ),
            ),
            Text(
              context.tr(
                'adhkar.progress',
                args: {
                  'completed': adhkarNumber(context, summary.completed),
                  'total': adhkarNumber(context, summary.total),
                  'read': adhkarNumber(context, summary.read),
                  'target': adhkarNumber(context, summary.target),
                },
              ),
              key: ValueKey('progress-count-${group.id}'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: adhkarTileSummaryStyle.copyWith(color: colors.muted),
            ),
          ] else
            Text(
              context.adhkarLabel('تحميل تقدّم اليوم…'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: adhkarTileSummaryStyle.copyWith(color: colors.muted),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host, colors = AppPalette.of(context);
    return ColoredBox(
      color: colors.background,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          host.widget.controller.quran,
          host.widget.controller,
        ]),
        builder: (context, _) => host.widget.controller.quran.repository == null
            ? const AppLoadingSkeleton()
            : FutureBuilder<AdhkarRepository>(
                future: host.source,
                builder: (context, snapshot) {
                  final repository = snapshot.data;
                  final needle = normalizeQuranSearch(query);
                  final groups =
                      repository?.groups
                          .where(
                            (g) => normalizeQuranSearch(
                              '${g.title} ${g.displayTitle(context)}',
                            ).toLowerCase().contains(needle.toLowerCase()),
                          )
                          .toList() ??
                      [];
                  return CustomScrollView(
                    key: const PageStorageKey('adhkar-section'),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Stack(
                          children: [
                            DirectoryHeader(
                              key: const ValueKey('adhkar-index-header'),
                              preferredHeight: 132,
                              title: context.adhkarLabel('أذكار المسلم'),
                              subtitle: context.adhkarLabel('اذكر الله واطمئن'),
                            ),
                            Positioned(
                              left: 12,
                              top: MediaQuery.paddingOf(context).top + 10,
                              child: IconButton.filledTonal(
                                key: const ValueKey('adhkar-index-settings'),
                                tooltip: context.tr('adhkar.settings'),
                                onPressed: _showOptions,
                                icon: const Icon(Icons.settings_outlined),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          16,
                          DirectoryHeader.contentSpacing,
                          16,
                          110,
                        ),
                        sliver: SliverList.list(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  key: const ValueKey('adhkar-open-search'),
                                  tooltip: context.tr('adhkar.findGroups'),
                                  onPressed: _showSearch,
                                  icon: const Icon(Icons.search),
                                ),
                                IconButton(
                                  key: const ValueKey('adhkar-open-library'),
                                  tooltip: context.tr('adhkar.libraryMenu'),
                                  onPressed: _showLibrary,
                                  icon: const Icon(Icons.bookmarks_outlined),
                                ),
                              ],
                            ),
                            _todaySection(context, groups),
                            if (snapshot.hasError)
                              _notice(
                                context,
                                context.adhkarLabel('تعذّر تحميل المصدر'),
                                action: () {
                                  host._source = null;
                                  host._managedSource = null;
                                  setState(() {});
                                },
                              ),
                            if (repository == null && !snapshot.hasError)
                              const AppLoadingSkeleton(page: false),
                            if (repository != null && groups.isEmpty)
                              _notice(
                                context,
                                context.adhkarLabel(
                                  'لا توجد مجموعات تطابق بحثك',
                                ),
                              ),
                            if (progressError != null ||
                                progress?.error != null)
                              _notice(
                                context,
                                progressError ?? progress!.error!,
                                action: _loadProgress,
                              ),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                const spacing = 10.0;
                                final columns = constraints.maxWidth >= 600
                                    ? 3
                                    : 2;
                                final width =
                                    (constraints.maxWidth -
                                        (columns - 1) * spacing) /
                                    columns;
                                return GridView.builder(
                                  // The outer scroll view owns system insets.
                                  padding: EdgeInsets.zero,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: groups.length,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: columns,
                                        crossAxisSpacing: spacing,
                                        mainAxisSpacing: spacing,
                                        mainAxisExtent: adhkarTileExtent(
                                          context,
                                          groups,
                                          width,
                                        ),
                                      ),
                                  itemBuilder: (context, index) =>
                                      _groupTile(context, groups[index]),
                                );
                              },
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
}

IconData _groupIcon(String name) => switch (name) {
  'sun' => Icons.wb_sunny_outlined,
  'moon' => Icons.nightlight_outlined,
  'mosque' => Icons.mosque_outlined,
  'home' => Icons.home_outlined,
  'compass' => Icons.explore_outlined,
  _ => Icons.eco_outlined,
};
InputDecoration _input(BuildContext context, String hint, {IconData? icon}) {
  final colors = AppPalette.of(context);
  return InputDecoration(
    hintText: context.adhkarLabel(hint),
    prefixIcon: icon == null ? null : Icon(icon, color: colors.tealHeading),
    filled: true,
    fillColor: colors.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: colors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: colors.border),
    ),
  );
}

Widget _card(
  BuildContext context, {
  required Widget child,
  VoidCallback? onTap,
  Key? key,
  EdgeInsets padding = const EdgeInsets.all(16),
}) {
  final colors = AppPalette.of(context);
  return Material(
    key: key,
    color: colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: BorderSide(color: colors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

Widget _notice(BuildContext context, String text, {VoidCallback? action}) =>
    Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            context.adhkarLabel(text),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppPalette.of(context).muted, height: 1.8),
          ),
          if (action != null)
            TextButton(
              onPressed: action,
              child: Text(context.adhkarLabel('إعادة المحاولة')),
            ),
        ],
      ),
    );

Future<bool> _confirm(
  BuildContext context,
  String title,
  String text, {
  String accept = 'تأكيد',
  String? detail,
}) async =>
    await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(context.adhkarLabel(title)),
        content: Text(
          [if (detail != null) detail, context.adhkarLabel(text)].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.adhkarLabel('إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.adhkarLabel(accept)),
          ),
        ],
      ),
    ) ??
    false;
