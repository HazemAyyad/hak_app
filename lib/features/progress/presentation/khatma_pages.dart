part of 'progress_page.dart';

Color _kAccent(BuildContext context) =>
    appAccent(context, const Color(0xFF2A8C82));

String _kt(BuildContext context, String ar, String en, [String? tr]) =>
    switch (_progressFormats(context).code.split('_').first.split('-').first) {
      'ar' => ar,
      'tr' => tr ?? en,
      _ => en,
    };

String _kGoal(BuildContext context, int pages) => pages == 1
    ? _kt(context, 'صفحة واحدة يوميًا', 'One page daily', 'Günde bir sayfa')
    : _kt(
        context,
        '${_progressNumber(context, pages)} ${pages <= 10 ? 'صفحات' : 'صفحة'} يوميًا',
        '${_progressNumber(context, pages)} pages daily',
        'Günde ${_progressNumber(context, pages)} sayfa',
      );

Future<void> _openKhatmaGoal(
  BuildContext context,
  ProgressController c, {
  QuranKhatma? value,
  ReminderController? reminders,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: false,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppPalette.of(context).surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
  ),
  builder: (_) => _KhatmaForm(c: c, value: value, reminders: reminders),
);

class _KhatmaDashboard extends StatelessWidget {
  const _KhatmaDashboard({
    required this.c,
    required this.onClose,
    this.reminders,
  });
  final ProgressController c;
  final VoidCallback onClose;
  final ReminderController? reminders;
  @override
  Widget build(BuildContext context) {
    if (!c.available) return const SizedBox.shrink();
    final active = c.khatmas.where(
      (k) => k.archived != true && !c.completed(k),
    );
    final current = active.firstOrNull ?? c.khatmas.firstOrNull;
    if (current != null) {
      return _KhatmaDetails(
        c: c,
        id: current.id,
        onBack: onClose,
        reminders: reminders,
      );
    }
    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.surface,
        title: Text(_kt(context, 'ختمة', 'Khatma', 'Hatim')),
        leading: BackButton(onPressed: onClose),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KhatmaIcon(size: 100, color: _kAccent(context)),
              const SizedBox(height: 24),
              Text(
                _kt(
                  context,
                  'رحلتك مع القرآن',
                  'Your journey with the Quran',
                  'Kuran yolculuğunuz',
                ),
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _kt(
                  context,
                  'اختر هدفك، واقرأ وردك، واحفظ مكان توقّفك بضغطتين على الآية.',
                  'Choose your goal, read your portion and double-tap the last verse to save your place.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, height: 1.7),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                key: const ValueKey('khatma-create'),
                onPressed: () =>
                    _openKhatmaGoal(context, c, reminders: reminders),
                icon: const Icon(Icons.add),
                label: Text(context.progressLabel('إنشاء ختمة جديدة')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KhatmaForm extends StatefulWidget {
  const _KhatmaForm({required this.c, this.value, this.reminders});
  final ProgressController c;
  final QuranKhatma? value;
  final ReminderController? reminders;
  @override
  State<_KhatmaForm> createState() => _KhatmaFormState();
}

class _KhatmaFormState extends State<_KhatmaForm> {
  late int _days = widget.value == null ? 30 : khatmaPlan(widget.value!).length;
  late int? _daily =
      const [1, 5, 10, 15, 20, 40, 60].contains(widget.value?.pagesPerDay)
      ? null
      : widget.value?.pagesPerDay;
  bool _busy = false;
  QuranKhatma? get _latest => widget.value == null
      ? null
      : widget.c.khatmas.where((k) => k.id == widget.value!.id).firstOrNull;
  int get _remaining {
    final k = _latest ?? widget.value;
    if (k == null) return 604;
    final done = widget.c.readPages(k);
    var anchor = k.firstPage;
    while (anchor < k.lastPage && done.contains(anchor)) {
      anchor++;
    }
    return k.lastPage - anchor + 1;
  }

  int get _pages => _daily ?? (_remaining / _days).round().clamp(1, 604);
  int get _duration => math.max(1, _remaining ~/ _pages);
  void _setPages(int value) => setState(() => _daily = value.clamp(1, 604));
  Future<void> _save() async {
    if (_busy || !widget.c.available) return;
    final old = widget.value;
    final latest = _latest;
    if (old != null &&
        (latest == null || latest.activeEpoch != old.activeEpoch)) {
      return;
    }
    setState(() => _busy = true);
    final base =
        latest ??
        QuranKhatma(
          id: operationId(),
          title: 'ختمتي',
          startDate: widget.c.day,
          endDate: widget.c.day,
          epoch: operationId(),
        );
    final value = widget.c.replanKhatma(
      base,
      widget.c.day,

      pagesPerDay: _pages,
    );
    await widget.c.saveKhatma(value);
    if (!mounted) return;
    setState(() => _busy = false);
    if (widget.c.available && widget.c.error == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final end = civilDate(widget.c.day).add(Duration(days: _duration - 1));
    final reminder = widget.reminders;
    final offset = reminder?.prayer?.appliedHijriOffset(reminder.settings) ?? 0;
    return FractionallySizedBox(
      heightFactor: .97,
      child: ListenableBuilder(
        listenable: widget.c,
        builder: (context, _) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _kt(
                        context,
                        widget.value == null
                            ? 'هدف الختمة'
                            : 'تعديل هدف الختمة',
                        widget.value == null
                            ? 'Khatma goal'
                            : 'Edit khatma goal',
                      ),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _kt(context, 'إخفاء', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              AnimatedSize(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: Container(
                  key: const ValueKey('khatma-goal-summary'),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: p.paleTeal,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Align(
                          key: ValueKey(_pages),
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            _kGoal(context, _pages),
                            style: const TextStyle(
                              fontSize: 29,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _kt(
                          context,
                          switch (_pages) {
                            < 5 => 'أقل من ربع جزء كل يوم',
                            5 => '= ربع جزء كل يوم',
                            10 => '= نصف جزء كل يوم',
                            15 => '= ثلاثة أرباع جزء كل يوم',
                            20 => '= جزء واحد كل يوم',
                            40 => '= جزءان كل يوم',
                            60 => '= 3 أجزاء كل يوم',
                            _ =>
                              'حوالي ${(_pages / 20).toStringAsFixed(1)} جزء كل يوم',
                          },
                          _pages < 5
                              ? 'Less than a quarter juz each day'
                              : 'About ${(_pages / 20).toStringAsFixed(1)} juz each day',
                        ),
                        style: TextStyle(
                          color: _kAccent(context),
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          _goalMetric(
                            context,
                            '$_duration',
                            _kt(context, 'يومًا', 'days'),
                            _kt(context, 'المدة', 'Duration'),
                          ),
                          const SizedBox(width: 8),
                          _goalMetric(
                            context,
                            '$_duration',
                            _kt(context, 'قسمًا', 'portions'),
                            _kt(context, 'قسم لكل يوم', 'One per day'),
                          ),
                          const SizedBox(width: 8),
                          _goalMetric(
                            context,
                            '$_remaining',
                            _kt(context, 'صفحة', 'pages'),
                            _kt(
                              context,
                              widget.value == null ? 'الختمة كاملة' : 'المتبقي',
                              widget.value == null
                                  ? 'Full khatma'
                                  : 'Remaining',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule,
                            color: _kAccent(context),
                            size: 24,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _kt(
                                    context,
                                    'تنتهي بإذن الله في ${prayerHijriDate(end, correction: offset)}',
                                    'Finishes, God willing, on ${_progressFormats(context).gregorianDate(end)}',
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_progressFormats(context).weekday(end)} ${_progressFormats(context).gregorianDate(end)}',
                                  style: TextStyle(color: p.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _kt(context, 'أهداف شائعة', 'Popular goals', 'Yaygın hedefler'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final labels = [
                    (10, _kt(context, '10 أيام', '10 days')),
                    (15, _kt(context, '15 يومًا', '15 days')),
                    (30, _kt(context, 'شهر', 'A month')),
                    (40, _kt(context, '40 يومًا', '40 days')),
                    (60, _kt(context, 'شهران', '2 months')),
                    (120, _kt(context, '4 أشهر', '4 months')),
                    (604, _kt(context, '604 أيام', '604 days')),
                    (0, _kt(context, 'مخصص', 'Custom')),
                  ];
                  final columns = constraints.maxWidth < 330 ? 2 : 4;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in labels)
                        SizedBox(
                          width:
                              (constraints.maxWidth - (columns - 1) * 8) /
                              columns,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            decoration: BoxDecoration(
                              color:
                                  (_daily == null && _days == item.$1 ||
                                      _daily != null && item.$1 == 0)
                                  ? _kAccent(context)
                                  : p.background,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: TextButton(
                              key: ValueKey('khatma-goal-${item.$1}'),
                              style: TextButton.styleFrom(
                                foregroundColor:
                                    (_daily == null && _days == item.$1 ||
                                        _daily != null && item.$1 == 0)
                                    ? Colors.white
                                    : p.heading,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 10,
                                ),
                              ),
                              onPressed: () => item.$1 == 0
                                  ? setState(() => _daily = _pages)
                                  : setState(() {
                                      _days = item.$1;
                                      _daily = null;
                                    }),
                              child: Text(item.$2, textAlign: TextAlign.center),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              Text(
                _kt(
                  context,
                  'أو حدّد عدد الصفحات يوميًا',
                  'Or choose pages per day',
                ),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _kt(context, 'صفحات يوميًا', 'Pages daily'),
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('khatma-pages-minus'),
                    tooltip: _kt(context, 'صفحات أقل', 'Fewer pages'),
                    onPressed: _pages <= 1 ? null : () => _setPages(_pages - 1),
                    icon: const Icon(Icons.remove),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text(
                      _progressNumber(context, _pages),
                      key: ValueKey(_pages),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('khatma-pages-plus'),
                    tooltip: _kt(context, 'صفحات أكثر', 'More pages'),
                    onPressed: _pages >= 604
                        ? null
                        : () => _setPages(_pages + 1),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              Slider(
                key: const ValueKey('khatma-pages-slider'),
                value: _pages.toDouble(),
                min: 1,
                max: 604,
                divisions: 603,
                label: _progressNumber(context, _pages),
                onChanged: (v) => _setPages(v.round()),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _kt(context, '1 صفحة / يوم', '1 page / day'),
                    style: TextStyle(color: p.muted),
                  ),
                  Text(
                    _kt(context, '604 صفحة / يوم', '604 pages / day'),
                    style: TextStyle(color: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (widget.value != null)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: _kAccent(context),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _kt(
                          context,
                          'تقدّمك محفوظ، سيتغيّر فقط توزيع الصفحات المتبقية على الأيام',
                          'Your progress is saved. Only the remaining pages will be redistributed.',
                        ),
                      ),
                    ),
                  ],
                ),
              if (widget.c.error != null)
                Text(
                  widget.c.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('khatma-save-goal'),
                onPressed: _busy || !widget.c.available ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  backgroundColor: _kAccent(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  _busy
                      ? context.progressLabel('جارٍ الحفظ…')
                      : _kt(
                          context,
                          widget.value == null ? 'ابدأ الختمة' : 'تحديث الهدف',
                          widget.value == null ? 'Start khatma' : 'Update goal',
                        ),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _goalMetric(
    BuildContext context,
    String number,
    String unit,
    String caption,
  ) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 14),
      decoration: BoxDecoration(
        color: AppPalette.of(context).surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            '${_progressNumber(context, int.parse(number))} $unit',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            caption,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppPalette.of(context).muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class _KhatmaDetails extends StatelessWidget {
  const _KhatmaDetails({
    required this.c,
    required this.id,
    this.onBack,
    this.reminders,
  });
  final ProgressController c;
  final String id;
  final VoidCallback? onBack;
  final ReminderController? reminders;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final k = c.khatmas.where((k) => k.id == id).firstOrNull;
      if (k == null || !c.available) return const SizedBox.shrink();
      final p = AppPalette.of(context), plan = khatmaPlan(k);
      final read = c.lastRead(k);
      final done = c.completed(k), stopped = k.archived == true;
      final resume = c.resume(k);
      var current = plan.indexWhere(
        (part) => part.pages > 0 && part.last >= resume.page,
      );
      if (current < 0) current = plan.length - 1;
      final currentIndex = current;
      final daily =
          k.pagesPerDay ??
          ((k.lastPage - (k.planAnchorPage ?? k.firstPage) + 1) / plan.length)
              .ceil();
      return Scaffold(
        backgroundColor: p.background,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: AppBar(
              leadingWidth: 40,
              titleSpacing: 6,
              backgroundColor: p.surface,
              surfaceTintColor: Colors.transparent,
              title: Text(
                _kt(context, 'ختمة', 'Khatma', 'Hatim'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              leading: BackButton(
                onPressed: onBack ?? () => Navigator.pop(context),
              ),
              actions: [
                IconButton(
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 48,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: _kt(context, 'إعادة بدء الختمة', 'Restart khatma'),
                  icon: const Icon(Icons.restart_alt),
                  onPressed: () async {
                    if (await _confirm(
                      context,
                      'إعادة ضبط الختمة؟',
                      'تبدأ دورة جديدة من اليوم وتبقى القراءة السابقة محفوظة في التاريخ.',
                    )) {
                      await c.resetKhatma(k);
                    }
                  },
                ),
                IconButton(
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 48,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: _kt(context, 'إدارة التحميلات', 'Manage downloads'),
                  icon: const Icon(Icons.download_outlined),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => _KhatmaDownloads(c: c),
                    ),
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 48,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: _kt(context, 'تذكير الختمة', 'Khatma reminder'),
                  icon: const Icon(Icons.alarm_outlined),
                  onPressed: () =>
                      _openKhatmaReminder(context, c, k, reminders),
                ),
                IconButton(
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 48,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: _kt(context, 'الهدف', 'Goal'),
                  icon: const Icon(Icons.format_list_bulleted),
                  onPressed: () => _openKhatmaGoal(
                    context,
                    c,
                    value: k,
                    reminders: reminders,
                  ),
                ),
              ],
            ),
          ),
        ),
        body: Stack(
          children: [
            ListView.builder(
              key: ValueKey(
                'khatma-portions-${k.id}-${k.activeEpoch}-${k.planAnchorPage}',
              ),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 160),
              itemCount: plan.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  if (done || stopped) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        done
                            ? context.progressLabel(
                                'اكتملت الختمة، تقبّل الله منك',
                              )
                            : context.progressLabel('ختمة متوقفة'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }
                  if (k.startDate.compareTo(c.day) > 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        context.tr(
                          'progress.starts',
                          args: {'date': _progressDate(context, k.startDate)},
                        ),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                }
                if (index == plan.length + 1) return _history(context, k);
                final i = index - 1, portion = plan[i];
                final verses = c.repository.verses
                    .where(
                      (v) => v.page >= portion.first && v.page <= portion.last,
                    )
                    .toList();
                final complete =
                    verses.isNotEmpty &&
                    read != null &&
                    c.verseIndex(read) >= c.verseIndex(verses.last);
                final selected = !done && !stopped && i == currentIndex;
                final count = verses.isEmpty || read == null
                    ? 0
                    : verses
                          .where((v) => c.verseIndex(v) <= c.verseIndex(read))
                          .length;
                final fraction = verses.isEmpty ? 0.0 : count / verses.length;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOutCubic,
                    decoration: BoxDecoration(
                      color: selected
                          ? _kAccent(context).withValues(alpha: .16)
                          : p.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: selected ? _kAccent(context) : p.border,
                        width: selected ? 1.3 : 1,
                      ),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: ValueKey('khatma-plan-day-${i + 1}'),
                        borderRadius: BorderRadius.circular(22),
                        onTap:
                            stopped ||
                                portion.pages == 0 ||
                                k.startDate.compareTo(c.day) > 0
                            ? null
                            : () {
                                final start =
                                    selected &&
                                        resume.page >= portion.first &&
                                        resume.page <= portion.last
                                    ? resume
                                    : verses.first;
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => _KhatmaReader(
                                      c: c,
                                      k: k,
                                      verse: start,
                                      portion: portion,
                                      portionNumber: i + 1,
                                    ),
                                  ),
                                );
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 21,
                                backgroundColor: selected
                                    ? _kAccent(context)
                                    : complete
                                    ? p.paleTeal
                                    : p.background,
                                child: Text(
                                  _progressNumber(context, i + 1),
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : complete
                                        ? _kAccent(context)
                                        : p.muted,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_kt(context, 'القسم', 'Portion', 'Bölüm')} ${_progressNumber(context, i + 1)}${selected ? ' (${_progressFormats(context).percent(fraction)})' : ''}',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: complete ? p.muted : p.heading,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    if (selected) ...[
                                      LinearProgressIndicator(
                                        value: fraction,
                                        color: _kAccent(context),
                                        backgroundColor: _kAccent(
                                          context,
                                        ).withValues(alpha: .1),
                                        minHeight: 5,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _kt(
                                          context,
                                          'الآية الحالية: ${_progressNumber(context, (count + 1).clamp(1, math.max(1, verses.length)))} من ${_progressNumber(context, verses.length)}',
                                          'Current verse: ${(count + 1).clamp(1, math.max(1, verses.length))} of ${verses.length}',
                                        ),
                                        style: TextStyle(color: p.muted),
                                      ),
                                      const SizedBox(height: 6),
                                    ],
                                    Text(
                                      portion.pages == 0
                                          ? context.progressLabel('يوم راحة')
                                          : _kt(
                                              context,
                                              '${selected ? '' : 'عدد الآيات: ${_progressNumber(context, verses.length)} · '}عدد الصفحات: ${_progressNumber(context, portion.pages)}',
                                              '${selected ? '' : '${verses.length} verses · '}${portion.pages} pages',
                                            ),
                                      style: TextStyle(
                                        color: p.muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (complete)
                                Icon(
                                  Icons.check_circle,
                                  color: _kAccent(context),
                                )
                              else if (selected)
                                Icon(
                                  Icons.chevron_left,
                                  color: _kAccent(context),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            PositionedDirectional(
              start: 16,
              end: 16,
              bottom: 16 + MediaQuery.paddingOf(context).bottom,
              child: Container(
                key: const ValueKey('khatma-progress-summary'),
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  color: _kAccent(context),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: _kAccent(context).withValues(alpha: .22),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 7,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                _kt(
                                  context,
                                  'التقدم الإجمالي',
                                  'Overall progress',
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '· ${_kGoal(context, daily)}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TweenAnimationBuilder<double>(
                          duration: const Duration(milliseconds: 450),
                          tween: Tween(end: c.readingFraction(k)),
                          builder: (context, value, _) => Text(
                            '${_progressNumber(context, double.parse((value * 100).toStringAsFixed(1)))}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 19,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TweenAnimationBuilder<double>(
                      duration: const Duration(milliseconds: 450),
                      tween: Tween(end: c.readingFraction(k)),
                      builder: (context, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 7,
                        borderRadius: BorderRadius.circular(8),
                        color: Colors.white,
                        backgroundColor: Colors.white30,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
  Widget _history(BuildContext context, QuranKhatma k) => Column(
    children: [
      if (c.previousCycles(k).isNotEmpty)
        ExpansionTile(
          title: Text(context.progressLabel('سجل الدورات السابقة')),
          children: [
            for (final cycle in c.previousCycles(k))
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(
                  '${_progressNumber(context, cycle.pages)} ${_kt(context, 'صفحة', 'pages')}',
                ),
                subtitle: Text(_progressDate(context, cycle.day)),
              ),
          ],
        ),
      if (c.khatmas.length > 1)
        ExpansionTile(
          title: Text(_kt(context, 'سجل الختمات', 'Khatma history')),
          children: [
            for (final other in c.khatmas.where((v) => v.id != id))
              ListTile(
                title: Text(other.title),
                subtitle: Text(_progressDate(context, other.startDate)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => _KhatmaDetails(
                      c: c,
                      id: other.id,
                      reminders: reminders,
                    ),
                  ),
                ),
              ),
          ],
        ),
      TextButton(
        onPressed: () => _openKhatmaGoal(context, c, reminders: reminders),
        child: Text(context.progressLabel('إنشاء ختمة جديدة')),
      ),
      if (k.archived != true && !c.completed(k))
        TextButton(
          onPressed: () async {
            if (await _confirm(
              context,
              'إيقاف هذه الختمة؟',
              'تُنقل الخطة إلى سجل الختمات المتوقفة دون اعتبار الصفحات غير المقروءة مكتملة.',
            )) {
              await c.saveKhatma(k.copyWith(archived: true));
            }
          },
          child: Text(context.progressLabel('إيقاف الختمة')),
        ),
    ],
  );
}

Future<void> _openKhatmaReminder(
  BuildContext context,
  ProgressController c,
  QuranKhatma k,
  ReminderController? reminders,
) async {
  final loader = context
      .findAncestorWidgetOfExactType<ProgressPage>()
      ?.loadReminders;
  final service = reminders ?? await loader?.call();
  if (!context.mounted || !c.available) return;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppPalette.of(context).surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _KhatmaReminder(c: c, k: k, reminders: service),
  );
}

class _KhatmaReminder extends StatefulWidget {
  const _KhatmaReminder({required this.c, required this.k, this.reminders});
  final ProgressController c;
  final QuranKhatma k;
  final ReminderController? reminders;
  @override
  State<_KhatmaReminder> createState() => _KhatmaReminderState();
}

class _KhatmaReminderState extends State<_KhatmaReminder>
    with WidgetsBindingObserver {
  late bool _enabled = widget.k.reminderMinutes != null;
  late bool _overlay = widget.k.reminderOverlay;
  late int _minutes = widget.k.reminderMinutes ?? 21 * 60;
  late final Set<int> _days = widget.k.reminderWeekdays.toSet();
  bool _busy = false;
  bool _waitingOverlay = false;
  String? _deviceError;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingOverlay) {
      unawaited(_resumeOverlay());
    }
  }

  Future<void> _resumeOverlay() async {
    final reminders = widget.reminders;
    if (reminders == null || !widget.c.available) return;
    await reminders.reconcile(force: true);
    if (!mounted || !widget.c.available) return;
    _waitingOverlay = false;
    if (reminders.device.overlay) {
      await reminders.action('startOverlay');
      if (mounted && widget.c.available && reminders.error == null) {
        Navigator.pop(context);
      }
    } else {
      setState(
        () => _deviceError = _kt(
          context,
          'يلزم السماح بالعرض فوق التطبيقات لتفعيل التذكير العائم',
          'Allow display over other apps to enable the floating reminder',
        ),
      );
    }
  }

  Future<void> _save() async {
    if (_busy || !widget.c.available || _days.isEmpty) return;
    final latest = widget.c.khatmas
        .where((k) => k.id == widget.k.id)
        .firstOrNull;
    if (latest == null || latest.activeEpoch != widget.k.activeEpoch) return;
    setState(() => _busy = true);
    await widget.c.saveKhatma(
      latest.copyWith(
        reminderMinutes: _minutes,
        clearReminder: !_enabled,
        reminderWeekdays: _days.toList()..sort(),
        reminderOverlay: _overlay,
      ),
    );
    final reminders = widget.reminders;
    if (_enabled &&
        reminders != null &&
        widget.c.available &&
        widget.c.error == null) {
      await reminders.settings.set('enabled', true);
      await reminders.reconcile();
      if (!reminders.device.allowed) await reminders.action('notifications');
      if (_overlay) {
        if (!reminders.device.overlay) {
          _waitingOverlay = true;
          await reminders.action('overlayPermission');
        }
        if (reminders.device.overlay) await reminders.action('startOverlay');
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (_waitingOverlay) return;
    if (widget.c.available && widget.c.error == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = _kAccent(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _kt(context, 'تذكير الختمة', 'Khatma reminder'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            SwitchListTile(
              key: const ValueKey('khatma-reminder-enabled'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                _kt(context, 'تفعيل التذكير اليومي', 'Enable daily reminder'),
              ),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: _enabled
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 26),
                        Text(
                          _kt(context, 'أيام التذكير', 'Reminder days'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          textDirection: TextDirection.rtl,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (var day = 1; day <= 7; day++)
                              FilterChip(
                                key: ValueKey('khatma-reminder-day-$day'),
                                label: Text(
                                  _kt(
                                    context,
                                    [
                                      'إثنين',
                                      'ثلاثاء',
                                      'أربعاء',
                                      'خميس',
                                      'جمعة',
                                      'سبت',
                                      'أحد',
                                    ][day - 1],
                                    _progressFormats(
                                      context,
                                    ).weekday(DateTime.utc(2024, 1, day)),
                                  ),
                                ),
                                selected: _days.contains(day),
                                showCheckmark: false,
                                selectedColor: accent,
                                backgroundColor: p.background,
                                labelStyle: TextStyle(
                                  color: _days.contains(day)
                                      ? Colors.white
                                      : p.heading,
                                  fontWeight: FontWeight.w600,
                                ),
                                side: BorderSide.none,
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                onSelected: (v) => setState(() {
                                  if (v) {
                                    _days.add(day);
                                  } else if (_days.length > 1) {
                                    _days.remove(day);
                                  }
                                }),
                              ),
                          ],
                        ),
                        const Divider(height: 26),
                        Text(
                          _kt(context, 'وقت التذكير', 'Reminder time'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          decoration: BoxDecoration(
                            color: p.background,
                            borderRadius: BorderRadius.circular(19),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: ListTile(
                            title: Text(
                              _progressFormats(context).clock12(
                                DateTime(
                                  2000,
                                  1,
                                  1,
                                  _minutes ~/ 60,
                                  _minutes % 60,
                                ),
                              ),
                              style: const TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            trailing: TextButton(
                              onPressed: () async {
                                final time = await showTimePicker12h(
                                  context: context,
                                  useRootNavigator: false,
                                  initialTime: TimeOfDay(
                                    hour: _minutes ~/ 60,
                                    minute: _minutes % 60,
                                  ),
                                );
                                if (mounted && time != null) {
                                  setState(
                                    () =>
                                        _minutes = time.hour * 60 + time.minute,
                                  );
                                }
                              },
                              child: Text(_kt(context, 'تغيير', 'Change')),
                            ),
                          ),
                        ),
                        const Divider(height: 26),
                        SwitchListTile(
                          key: const ValueKey('khatma-reminder-overlay'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            _kt(
                              context,
                              'عرض فوق التطبيقات الأخرى',
                              'Display over other apps',
                            ),
                          ),
                          subtitle: Text(
                            _kt(
                              context,
                              'يعرض التذكير فوق أي تطبيق مفتوح',
                              'Shows the reminder over any open app',
                            ),
                          ),
                          value: _overlay,
                          onChanged: (v) => setState(() => _overlay = v),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
            if (widget.c.error != null) Text(widget.c.error!),
            if (_deviceError != null) Text(_deviceError!),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(color: accent),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.progressLabel('إلغاء')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('khatma-save-reminder'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _busy ? null : _save,
                    child: Text(
                      _busy
                          ? context.progressLabel('جارٍ الحفظ…')
                          : _kt(context, 'حفظ', 'Save'),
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
}
