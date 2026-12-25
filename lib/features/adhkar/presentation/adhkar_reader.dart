part of 'adhkar_host.dart';

class _AdhkarCelebration extends StatelessWidget {
  const _AdhkarCelebration();

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: 100,
        width: 172,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduced ? 1 : 0, end: 1),
          duration: reduced ? Duration.zero : const Duration(milliseconds: 840),
          builder: (context, value, badge) {
            final spread = Curves.easeOutCubic.transform(value);
            return Stack(
              alignment: Alignment.center,
              children: [
                for (final (index, point) in const [
                  Offset(-62, -22),
                  Offset(-72, 10),
                  Offset(-51, 31),
                  Offset(61, -28),
                  Offset(73, 3),
                  Offset(56, 28),
                  Offset(-21, -43),
                  Offset(21, -44),
                ].indexed)
                  Transform.translate(
                    offset: point * spread,
                    child: Transform.rotate(
                      angle: (index.isEven ? 1 : -1) * .42 * spread,
                      child: Opacity(
                        opacity: (spread * 1.4).clamp(0.0, 1.0),
                        child: Icon(
                          index % 3 == 0 ? Icons.auto_awesome : Icons.circle,
                          color: index.isEven
                              ? colors.gold
                              : colors.tealHeading,
                          size: index % 3 == 0 ? 17 : 6,
                        ),
                      ),
                    ),
                  ),
                Transform.scale(
                  scale: .78 + .22 * Curves.easeOutBack.transform(spread),
                  child: badge,
                ),
              ],
            );
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.paleTeal,
              border: Border.all(
                color: colors.tealHeading.withValues(alpha: .24),
                width: 2,
              ),
            ),
            child: SizedBox.square(
              dimension: 70,
              child: Icon(
                Icons.check_rounded,
                size: 40,
                color: colors.tealHeading,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdhkarReader extends StatefulWidget {
  const _AdhkarReader({required this.host, required this.controller});
  final AdhkarSectionPageState host;
  final AdhkarSessionController controller;
  @override
  State<_AdhkarReader> createState() => _AdhkarReaderState();
}

class _AdhkarReaderState extends State<_AdhkarReader>
    with WidgetsBindingObserver, RouteAware {
  final volume = AdhkarVolumeControls();
  final _listScroll = ItemScrollController();
  final _readingTime = Stopwatch();
  bool _allowPop = false,
      _completionShown = false,
      _resumed = true,
      _saved = false;
  int _dialogs = 0;
  final _pendingCounts = <String, int>{};
  final _visibleRemaining = <String, int>{};
  int _displayRemaining(String id) => _visibleRemaining[id] ?? c.remaining(id);
  Set<String> _savedItems = {};
  bool _routeVisible = true;
  ModalRoute<dynamic>? _route;
  AdhkarSessionController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _completionShown = c.completed;
    c.addListener(_changed);
    widget.host.visible.addListener(_visibilityChanged);
    _visibilityChanged();
    unawaited(_loadSaved());
  }

  @override
  void dispose() {
    widget.host.routes.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_changed);
    widget.host.visible.removeListener(_visibilityChanged);
    unawaited(volume.dispose());
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _route) {
      widget.host.routes.unsubscribe(this);
      _route = route;
      widget.host.routes.subscribe(this, route);
    }
  }

  @override
  void didPush() {
    _routeVisible = true;
    _visibilityChanged();
  }

  @override
  void didPopNext() {
    _routeVisible = true;
    _visibilityChanged();
  }

  @override
  void didPushNext() {
    _routeVisible = false;
    _visibilityChanged();
  }

  @override
  void didPop() {
    _routeVisible = false;
    _visibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _visibilityChanged();
    if (_resumed) unawaited(c.refresh());
  }

  void _visibilityChanged() {
    final enabled =
        mounted &&
        widget.host.visible.value &&
        _resumed &&
        _routeVisible &&
        _dialogs == 0 &&
        c.available &&
        c.settings.mode == DhikrReadingMode.focus &&
        c.settings.volumeKeys;
    unawaited(
      volume
          .setEnabled(enabled, () {
            if (mounted &&
                widget.host.visible.value &&
                _resumed &&
                _routeVisible &&
                _dialogs == 0 &&
                c.available) {
              unawaited(_count(c.current));
            }
          })
          .catchError((Object _) {}),
    );
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _visibilityChanged();
    _saved = _savedItems.contains(c.current.id);
    if (!c.completed) _completionShown = false;
    if (c.completed &&
        c.available &&
        !_completionShown &&
        _dialogs == 0 &&
        _routeVisible &&
        widget.host.visible.value &&
        _resumed) {
      _completionShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            c.available &&
            _routeVisible &&
            widget.host.visible.value &&
            _resumed) {
          unawaited(_completion());
        } else {
          _completionShown = false;
        }
      });
    }
  }

  Future<void> _loadSaved() async {
    if (!c.available) return;
    try {
      final value = await c.activity.store.entity(
        c.scope,
        'group:${AdhkarRepository.savedGroupId}',
      );
      final group = value is PersonalDhikrGroup ? value : null;
      if (mounted) {
        setState(() {
          _savedItems = group?.itemIds.toSet() ?? {};
          _saved = _savedItems.contains(c.current.id);
        });
      }
    } catch (_) {
      if (mounted) {
        widget.host._message('تعذّر قراءة الأذكار المحفوظة؛ أعد المحاولة');
      }
    }
  }

  Future<T?> _overlay<T>(Future<T?> Function() action) async {
    _dialogs++;
    _visibilityChanged();
    try {
      return await action();
    } finally {
      _dialogs--;
      if (mounted) _visibilityChanged();
    }
  }

  Future<void> _leave() async {
    if (_dialogs > 0) return;
    final leave =
        !c.settings.confirmExit ||
        !c.available ||
        await _overlay(
              () => _confirm(
                context,
                context.adhkarLabel('مغادرة الأذكار؟'),
                context.adhkarLabel('تقدّمك محفوظ، ويمكنك استكماله لاحقًا.'),
                accept: context.adhkarLabel('مغادرة'),
                detail: sessionDurationMessage(context, _readingTime.elapsed),
              ),
            ) ==
            true;
    if (!leave || !mounted) return;
    await c.flush();
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop();
  }

  Future<void> _completion() async {
    final elapsed = _readingTime.elapsed;
    final done = await _overlay(
      () => showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          icon: const _AdhkarCelebration(),
          title: Text(
            dialog.adhkarLabel('تقبّل الله منك'),
            textAlign: TextAlign.center,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                dialog.adhkarLabel('أتممت أذكار هذه الجلسة، وحُفظ تقدمك.'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                sessionDurationMessage(dialog, elapsed),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(dialog.adhkarLabel('تراجع')),
            ),
            FilledButton(
              key: const ValueKey('adhkar-completion-done'),
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(dialog.adhkarLabel('تم')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || !c.available) return;
    if (done == false) {
      await c.undo();
    } else if (done == true) {
      await c.flush();
      if (!mounted ||
          !c.available ||
          !c.completed ||
          _route?.isCurrent != true) {
        return;
      }
      _allowPop = true;
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _count(DhikrEntry item) async {
    final display = _displayRemaining(item.id);
    if (!c.available || display == 0) return;
    final before = c.remaining(item.id);
    setState(() {
      _pendingCounts[item.id] = (_pendingCounts[item.id] ?? 0) + 1;
      _visibleRemaining[item.id] = display - 1;
    });
    try {
      await c.count(item.id);
    } finally {
      final pending = (_pendingCounts[item.id] ?? 1) - 1;
      if (pending == 0) {
        _pendingCounts.remove(item.id);
        _visibleRemaining.remove(item.id);
      } else {
        _pendingCounts[item.id] = pending;
      }
      if (mounted) setState(() {});
    }
    if (!mounted || c.remaining(item.id) >= before) return;
    if (c.settings.hapticZero && c.remaining(item.id) == 0) {
      unawaited(HaqVibration.completion());
    } else if (c.settings.hapticEvery) {
      unawaited(HaqVibration.light());
    }
    if (c.settings.mode == DhikrReadingMode.list &&
        c.settings.autoAdvance &&
        c.current.id != item.id &&
        _listScroll.isAttached) {
      final entries = c.items
          .where(
            (entry) => !c.settings.hideCompleted || c.remaining(entry.id) > 0,
          )
          .toList();
      final index = entries.indexWhere((entry) => entry.id == c.current.id);
      if (index >= 0)
        unawaited(
          _listScroll.scrollTo(
            index: index,
            duration: const Duration(milliseconds: 250),
          ),
        );
    }
  }

  Future<void> _favorite([DhikrEntry? item]) async {
    try {
      await PersonalAdhkar(c.activity).toggleSaved(item?.id ?? c.current.id);
      await _loadSaved();
    } catch (_) {
      widget.host._message('تعذّر حفظ الذكر؛ أعد المحاولة');
    }
  }

  void _share(DhikrEntry item) {
    unawaited(
      _overlay(
        () => chooseContentShare(
          context,
          ShareCardContent.adhkar(
            item.text,
            heading: context.tr(
              'sharing.fromGroup',
              fallback: 'من {group}',
              args: {'group': c.group.displayTitle(context)},
            ),
          ),
        ),
      ),
    );
  }

  PersonalDhikrGroup? get _editableGroup {
    final group = c.group;
    if (group.id == 'personal:all') return null;
    return group.personal ??
        PersonalDhikrGroup(
          id: group.id.startsWith('daily:')
              ? adhkarIdentity('override:${group.id}')
              : group.id.substring('group:'.length),
          title: group.title,
          itemIds: group.itemIds,
        );
  }

  Future<void> _addToGroup() async {
    if (!c.available || _dialogs > 0) return;
    final added = await _overlay(
      () => _editDhikrDialog(
        context,
        PersonalAdhkar(c.activity),
        addToGroup: _editableGroup,
      ),
    );
    if (added == true && mounted && c.activity.scope == c.scope) {
      await _reopen();
    }
  }

  Future<void> _editPersonalInGroup() async {
    final entries = c.items.where((item) => item.personal).toList();
    final selected = await _overlay(
      () => showDialog<DhikrEntry>(
        context: context,
        useRootNavigator: false,
        builder: (context) => SimpleDialog(
          title: Text(context.tr('adhkar.editMode')),
          children: [
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                child: Text(context.tr('adhkar.noPersonalToEdit')),
              ),
            for (final entry in entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, entry),
                child: Text(
                  entry.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.adhkarLabel('تم')),
            ),
          ],
        ),
      ),
    );
    if (mounted && c.available && selected != null) {
      await _options('edit', selected);
    }
  }

  Future<void> _options(String action, DhikrEntry item) async {
    switch (action) {
      case 'share':
        _share(item);
      case 'save':
        await _favorite(item);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.text));
        widget.host._message('تم نسخ الذكر');
      case 'complete':
        await c.count(item.id, complete: true);
      case 'restart':
        if (await _overlay(
              () => _confirm(
                context,
                context.adhkarLabel('بدء العدّ من جديد؟'),
                context.adhkarLabel(
                  'يبدأ عدّ جديد، ويبقى تاريخ الجلسة محفوظًا.',
                ),
                accept: context.adhkarLabel('ابدأ من جديد'),
              ),
            ) ==
            true) {
          await c.restart();
        }
      case 'source':
        await _overlay(
          () => showDialog<void>(
            context: context,
            useRootNavigator: false,
            builder: (context) => AlertDialog(
              title: Text(context.adhkarLabel('مصدر الذكر')),
              content: SingleChildScrollView(
                child: SelectableText(
                  context.tr(
                    'adhkar.sourceNotice',
                    args: {'source': item.source, 'url': item.sourceUrl ?? ''},
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.adhkarLabel('تم')),
                ),
              ],
            ),
          ),
        );
      case 'edit':
        final edited = await _overlay(
          () =>
              _editDhikrDialog(context, PersonalAdhkar(c.activity), item: item),
        );
        if (edited == true && item.personal) await _reopen();
      case 'removeFromGroup':
        final model = _editableGroup;
        if (model != null &&
            await _overlay(
                  () => _confirm(
                    context,
                    context.tr('requested.removeDhikr'),
                    context.tr('requested.keepHistory'),
                    accept: context.adhkarLabel('إزالة'),
                  ),
                ) ==
                true) {
          if (!mounted || !c.available) return;
          await PersonalAdhkar(c.activity).saveGroup(
            id: model.id,
            title: model.title,
            order: model.order,
            items: model.itemIds.where((id) => id != item.id).toList(),
          );
          await _reopen();
        }
      case 'delete':
        if (item.personal &&
            await _overlay(
                  () => _confirm(
                    context,
                    context.adhkarLabel('حذف الذكر الشخصي؟'),
                    context.adhkarLabel(
                      'يُحذف من مجموعاتك، ويبقى تاريخ قراءتك محفوظًا.',
                    ),
                    accept: context.adhkarLabel('حذف'),
                  ),
                ) ==
                true) {
          await PersonalAdhkar(
            c.activity,
          ).deleteDhikr(item.id.substring('dhikr:'.length));
          await _reopen();
        }
      case 'group':
      case 'reorder':
        final repository = await widget.host.source;
        final library = await repository.library(c.activity.store, c.scope);
        if (!mounted || !c.available) return;
        final model = _editableGroup;
        if (model == null) return;
        final changed = await _overlay(
          () => showDialog<bool>(
            context: context,
            useRootNavigator: false,
            builder: (_) => _GroupEditDialog(
              editor: PersonalAdhkar(c.activity),
              library: library,
              group: model,
              reorderOnly: action == 'reorder',
              readOnlyTitle:
                  c.group.id.startsWith('daily:') ||
                  model.id == AdhkarRepository.savedGroupId,
            ),
          ),
        );
        if (changed == true && mounted) {
          await _reopen();
        }
    }
  }

  Future<void> _reopen() async {
    if (!mounted || !c.available) return;
    _routeVisible = false;
    _visibilityChanged();
    await c.flush();
    if (!mounted || !c.available || _route?.isCurrent != true) return;
    final host = widget.host;
    final groupId = c.group.id;
    setState(() => _allowPop = true);
    Navigator.pop(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (host.mounted) {
        unawaited(host.openGroup(groupId, promptOnResume: false));
      }
    });
  }

  Widget _listMenu(DhikrEntry item) => PopupMenuButton<String>(
    tooltip: context.adhkarLabel('خيارات الذكر'),
    onSelected: (value) => _options(value, item),
    itemBuilder: (_) => [
      for (final (id, label) in [
        ('copy', context.adhkarLabel('نسخ النص')),
        ('share', context.adhkarLabel('مشاركة')),
        (
          'save',
          _savedItems.contains(item.id)
              ? context.adhkarLabel('إزالة من المحفوظات')
              : context.adhkarLabel('حفظ الذكر'),
        ),
        ('complete', context.adhkarLabel('إكمال هذا الذكر')),
        (
          'edit',
          item.personal
              ? context.adhkarLabel('تعديل الذكر الشخصي')
              : context.adhkarLabel('حفظ نسخة شخصية'),
        ),
        if (_editableGroup != null)
          ('removeFromGroup', context.tr('requested.removeFromGroup')),
        if (item.personal) ('delete', context.adhkarLabel('حذف الذكر الشخصي')),
        if (c.group.id != 'personal:all')
          ('group', context.adhkarLabel('تعديل المجموعة وترتيب الأذكار')),
      ])
        PopupMenuItem(value: id, child: Text(label)),
    ],
  );

  Future<void> _settings() => _overlay(() async {
    final action = await _showAdhkarSettingsMenu(context);
    if (!mounted || !c.available || action == null) return;
    if (action == _AdhkarSettingsAction.display) {
      await _showAdhkarDisplaySettings(
        context,
        settings: c.settings,
        onSave: c.saveSettings,
        volumeSupported: volume.supported,
      );
    } else {
      await _openAdhkarReminderSettings(
        context,
        widget.host.widget.controller,
        action,
      );
    }
  });

  Widget _entry(BuildContext context, DhikrEntry item) {
    final colors = AppPalette.of(context),
        remaining = _displayRemaining(item.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          context,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.displayTitle(context),
                      textDirection: adhkarTextDirection(
                        item.displayTitle(context),
                      ),
                      style: TextStyle(
                        color: colors.gold,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  _listMenu(item),
                ],
              ),
              const SizedBox(height: 22),
              DhikrTapSelection(
                onTap: c.settings.tapText && c.available
                    ? () => _count(item)
                    : null,
                child: _readingText(context, item),
              ),
              const SizedBox(height: 16),
              Semantics(
                button: true,
                label: context.tr(
                  'adhkar.remaining',
                  args: {
                    'count': adhkarNumber(context, remaining),
                    'total': adhkarNumber(context, c.session.targets[item.id]!),
                  },
                ),
                child: Material(
                  color: remaining == 0
                      ? const Color(0xFFB84949)
                      : const Color(0xFF278B83),
                  shape: const CircleBorder(),
                  child: InkWell(
                    key: ValueKey('count-${item.id}'),
                    customBorder: const CircleBorder(),
                    onTap: c.available ? () => _count(item) : null,
                    child: SizedBox.square(
                      dimension: 82,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              adhkarNumber(context, remaining),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                          ),
                          Text(
                            remaining == 0
                                ? context.adhkarLabel('تمّ')
                                : context.adhkarLabel('متبقّي'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      key: ValueKey('item-progress-${item.id}'),
                      value: 1 - remaining / c.session.targets[item.id]!,
                      minHeight: 7,
                      color: colors.tealHeading,
                      backgroundColor: colors.border,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr(
                        'adhkar.counterProgress',
                        args: {
                          'percent': adhkarPercent(
                            context,
                            (1 - remaining / c.session.targets[item.id]!).clamp(
                              0,
                              1,
                            ),
                          ),
                          'count': adhkarNumber(
                            context,
                            c.session.targets[item.id]! - remaining,
                          ),
                          'total': adhkarNumber(
                            context,
                            c.session.targets[item.id]!,
                          ),
                        },
                      ),
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (c.activity.scope != c.scope) {
      return ColoredBox(
        color: AppPalette.of(context).background,
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.adhkarLabel('تغيّر الحساب؛ افتح أذكار الحساب الحالي'),
                ),
                TextButton(
                  onPressed: _leave,
                  child: Text(context.adhkarLabel('العودة للأذكار')),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final dim = c.settings.mode == DhikrReadingMode.focus && c.settings.dim;
    final content = Builder(
      builder: (context) {
        if (c.settings.mode != DhikrReadingMode.list) {
          return _readingPage(context);
        }
        final colors = AppPalette.of(context);
        final entries = c.items
            .where(
              (item) => !c.settings.hideCompleted || c.remaining(item.id) > 0,
            )
            .toList();
        return ColoredBox(
          color: colors.background,
          child: SafeArea(
            child: Column(
              children: [
                _readerToolbar(context),
                if (c.error != null || !c.available)
                  _notice(
                    context,
                    c.error ??
                        context.adhkarLabel(
                          'تغيّر الحساب أو اليوم؛ ارجع لفتح أذكارك الحالية',
                        ),
                  ),
                if (c.completed)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      context.adhkarLabel('تقبّل الله منك • اكتملت الجلسة'),
                    ),
                  ),
                Expanded(
                  child: ScrollablePositionedList.builder(
                    key: PageStorageKey('reader-${c.session.id}-list'),
                    itemScrollController: _listScroll,
                    initialScrollIndex: entries.isEmpty
                        ? 0
                        : c.cursor.clamp(0, entries.length - 1),
                    padding: const EdgeInsets.all(16),
                    itemCount: entries.length,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _entry(context, entries[index]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    return PopScope<Object?>(
      canPop: _allowPop || !c.settings.confirmExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: dim
          ? Theme(
              data: Theme.of(context).copyWith(
                brightness: Brightness.dark,
                extensions: [
                  AppAccent(
                    Theme.of(context).extension<AppAccent>()?.color ??
                        AppColor.haq,
                    Brightness.dark,
                    darkStyle: AppDarkStyle.black,
                  ),
                ],
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF278B83),
                  brightness: Brightness.dark,
                ),
              ),
              child: content,
            )
          : content,
    );
  }
}
