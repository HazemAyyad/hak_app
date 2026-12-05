part of 'sakinah_page.dart';

class _SakinahSessionPage extends StatefulWidget {
  const _SakinahSessionPage({
    required this.controller,
    required this.activity,
    required this.scope,
    required this.path,
    required this.pattern,
    required this.minutes,
    required this.routes,
    required this.reduced,
    required this.haptic,
    required this.record,
    this.clock,
  });
  final ReligiousController controller;
  final ReligiousActivityController activity;
  final String scope;
  final int path, minutes;
  final BreathingPattern pattern;
  final RouteObserver<ModalRoute<dynamic>> routes;
  final bool reduced, haptic, record;
  final Duration Function()? clock;
  @override
  State<_SakinahSessionPage> createState() => _SakinahSessionPageState();
}

class _SakinahSessionPageState extends State<_SakinahSessionPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver, RouteAware {
  late final BreathingSession session;
  late final String _id = operationId();
  late bool _hapticEnabled = widget.haptic;
  late final Ticker _ticker;
  ModalRoute<dynamic>? _route;
  bool _ending = false, _saving = false, _saved = false, _foreground = true;
  String? _error;
  SakinahRecord? _record;
  BreathingPhase? _lastPhase;
  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => session.tick());
    session = BreathingSession(
      pattern: widget.pattern,
      duration: Duration(minutes: widget.minutes),
      monotonicClock: widget.clock,
    )..addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    session.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route && route != null) {
      widget.routes.unsubscribe(this);
      _route = route;
      widget.routes.subscribe(this, route);
    }
  }

  @override
  void didPushNext() {
    session.pause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) session.pause();
  }

  void _changed() {
    if (!mounted) return;
    if (session.finished || session.status == BreathingStatus.paused) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    if (session.status != BreathingStatus.running ||
        !_foreground ||
        !_hapticEnabled) {
      if (_lastPhase != null) unawaited(HaqVibration.cancel());
      _lastPhase = null;
    } else if (session.current.phase != _lastPhase) {
      final current = session.current;
      _lastPhase = current.phase;
      final remaining = Duration(
        milliseconds: math.min(
          session.remaining.inMilliseconds,
          (widget.pattern.seconds[current.phase.index] *
                  1000 *
                  (1 - current.fraction))
              .round(),
        ),
      );
      unawaited(
        HaqVibration.breathing(switch (current.phase) {
          BreathingPhase.inhale => HaqVibrationPhase.inhale,
          BreathingPhase.exhale => HaqVibrationPhase.exhale,
          _ => HaqVibrationPhase.hold,
        }, remaining),
      );
    }
    if (session.finished) {
      _ticker.stop();
      if (!_saving && !_saved && _error == null) unawaited(_save());
    }
    setState(() {});
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    if (!widget.record) {
      _saved = true;
      return;
    }
    _saving = true;
    try {
      _record ??= await SakinahRecord.create(
        widget.activity,
        widget.scope,
        _id,
        sakinahPaths[widget.path],
        session,
      );
      final saved = await _record!.save();
      if (mounted) {
        _saved = saved;
        _error = saved ? null : 'تغيّر الحساب؛ لم تحفظ الجلسة في الحساب الجديد';
      }
    } catch (_) {
      if (mounted) _error = 'تعذّر حفظ الجلسة؛ يمكنك إعادة المحاولة';
    } finally {
      _saving = false;
      if (mounted) setState(() {});
    }
  }

  void _togglePause() {
    if (_ending || !_foreground || session.finished) return;
    if (session.status == BreathingStatus.paused) {
      session.resume();
    } else {
      session.pause();
    }
  }

  Future<void> _end() async {
    if (_ending || session.finished) return;
    _ending = true;
    final wasPaused = session.status == BreathingStatus.paused;
    session.pause();
    final elapsed = session.elapsed;
    final end = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(context.sakinahLabel('إنهاء الجلسة مبكرًا؟')),
        content: Text(
          '${sessionDurationMessage(context, elapsed)}\n\n'
          '${context.sakinahLabel('يمكنك المتابعة من مكانك. الإنهاء المبكر يحفظ وقت التنفّس الفعلي فقط إذا اخترت الحفظ، ولا يعتبر جلسة مكتملة.')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.sakinahLabel('متابعة الجلسة')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.sakinahLabel('إنهاء الجلسة')),
          ),
        ],
      ),
    );
    _ending = false;
    if (!mounted) return;
    if (end == true) {
      session.cancel();
    } else if (!wasPaused && _foreground) {
      session.resume();
    }
  }

  @override
  void dispose() {
    if (_lastPhase != null) unawaited(HaqVibration.cancel());
    _ticker.dispose();
    widget.routes.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_changed);
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: session.finished,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_end());
    },
    child: session.finished
        ? _SakinahLayout(
            title: session.status == BreathingStatus.completed
                ? context.sakinahLabel('اكتملت الجلسة')
                : context.sakinahLabel('انتهت الجلسة'),
            subtitle: context.sakinahLabel(
              _managedSakinahText(
                widget.controller,
                widget.path,
                'name',
                sakinahNames[widget.path],
              ),
            ),
            onBack: () => Navigator.pop(context),
            children: _closing(context),
          )
        : _active(context),
  );

  Widget _active(BuildContext context) {
    final p = AppPalette.of(context);
    final paused = session.status == BreathingStatus.paused;
    final preparing = session.status == BreathingStatus.preparing;
    final reduced = widget.reduced || MediaQuery.disableAnimationsOf(context);
    final phase = session.current;
    final expansion = switch (phase.phase) {
      BreathingPhase.inhale => phase.fraction,
      BreathingPhase.holdIn => 1.0,
      BreathingPhase.exhale => 1 - phase.fraction,
      BreathingPhase.holdOut => 0.0,
    };
    final words = _managedSakinahList(
      widget.controller,
      widget.path,
      'dhikr',
      sakinahDhikr[widget.path],
    );
    final visible =
        !preparing && phase.phase == BreathingPhase.exhale && words.isNotEmpty;
    final word = visible ? words[session.cycles % words.length] : '';
    final wordStyle = TextStyle(
      fontFamily: 'AmiriQuran',
      color: p.heading,
      fontSize: 24,
      height: 1.9,
    );
    final label = paused
        ? context.sakinahLabel('متوقف مؤقتًا')
        : preparing
        ? context.sakinahLabel('استعد بهدوء')
        : [
            context.sakinahLabel('شهيق'),
            context.sakinahLabel('أمسك'),
            context.sakinahLabel('زفير'),
            context.sakinahLabel('أمسك'),
          ][phase.phase.index];
    return Scaffold(
      backgroundColor: p.background,
      body: GestureDetector(
        key: const ValueKey('breathing-tap-surface'),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _togglePause,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    IconButton(
                      key: const ValueKey('breathing-exit'),
                      tooltip: context.sakinahLabel('إنهاء الجلسة'),
                      onPressed: _end,
                      icon: const Icon(Icons.close),
                      color: p.heading,
                    ),
                    Expanded(
                      child: Text(
                        context.sakinahLabel(
                          _managedSakinahText(
                            widget.controller,
                            widget.path,
                            'name',
                            sakinahNames[widget.path],
                          ),
                        ),
                        style: TextStyle(
                          color: p.heading,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('breathing-haptic'),
                      tooltip: _hapticEnabled
                          ? context.sakinahLabel('إيقاف اهتزاز الجلسة')
                          : context.sakinahLabel('تشغيل اهتزاز الجلسة'),
                      isSelected: _hapticEnabled,
                      onPressed: () {
                        _hapticEnabled = !_hapticEnabled;
                        _changed();
                      },
                      icon: const Icon(Icons.vibration),
                      color: p.muted,
                      selectedIcon: Icon(Icons.vibration, color: p.tealHeading),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, limits) {
                    // Reserve the tallest dhikr at the user's font scale, including
                    // while hidden, so switching phases never moves the circle.
                    var wordHeight =
                        MediaQuery.textScalerOf(context).scale(24) * 3.8;
                    for (final text in words) {
                      final painter = TextPainter(
                        text: TextSpan(text: text, style: wordStyle),
                        textDirection: TextDirection.rtl,
                        textScaler: MediaQuery.textScalerOf(context),
                      )..layout(maxWidth: math.max(1, limits.maxWidth - 48));
                      wordHeight = math.max(wordHeight, painter.height);
                      painter.dispose();
                    }
                    final diameter = math.min(220.0, limits.maxWidth - 64);
                    final minHeight = diameter + wordHeight + 220;
                    return SingleChildScrollView(
                      child: SizedBox(
                        height: math.max(limits.maxHeight, minHeight),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  label,
                                  key: const ValueKey('breathing-phase'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: p.tealHeading,
                                  ),
                                ),
                              ),
                              SizedBox.square(
                                dimension: diameter,
                                key: const ValueKey('breathing-circle'),
                                child: Center(
                                  child: SizedBox.square(
                                    key: const ValueKey('breathing-disc'),
                                    dimension:
                                        diameter *
                                        (reduced ? .85 : .45 + expansion * .55),
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        painter: _BreathingCircle(p.dark, 1),
                                        child: preparing
                                            ? Center(
                                                child: Text(
                                                  '${session.preparationSeconds}',
                                                  style: TextStyle(
                                                    color: p.tealHeading,
                                                    fontSize: 22,
                                                  ),
                                                ),
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                key: const ValueKey('breathing-dhikr-slot'),
                                height: wordHeight,
                                child: Center(
                                  child: AnimatedSwitcher(
                                    duration: reduced
                                        ? Duration.zero
                                        : const Duration(milliseconds: 350),
                                    child: word.isEmpty
                                        ? const SizedBox(
                                            key: ValueKey('silent-phase'),
                                          )
                                        : Text(
                                            word,
                                            key: ValueKey(word),
                                            textAlign: TextAlign.center,
                                            style: wordStyle,
                                          ),
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton.icon(
                                    key: const ValueKey('breathing-pause'),
                                    onPressed: _togglePause,
                                    icon: Icon(
                                      paused
                                          ? Icons.play_arrow_rounded
                                          : Icons.pause_rounded,
                                      size: 20,
                                    ),
                                    label: Text(
                                      paused
                                          ? context.sakinahLabel('متابعة')
                                          : context.sakinahLabel('إيقاف مؤقت'),
                                    ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: p.tealHeading,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      '${(session.remainingSeconds ~/ 60).toString().padLeft(2, '0')}:${(session.remainingSeconds % 60).toString().padLeft(2, '0')}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: p.muted,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    context.tr(
                                      'sakinah.cycles',
                                      args: {
                                        'count': _sNumber(
                                          context,
                                          session.cycles,
                                        ),
                                      },
                                    ),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: p.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _closing(BuildContext context) {
    final p = AppPalette.of(context),
        repo = widget.controller.quran.repository!;
    return [
      _sPanel(
        context,
        Column(
          children: [
            Icon(
              session.status == BreathingStatus.completed
                  ? Icons.check
                  : Icons.stop_circle_outlined,
              color: const Color(0xFFC7A45A),
              size: 54,
            ),
            const SizedBox(height: 12),
            Text(
              session.status == BreathingStatus.completed
                  ? context.sakinahLabel('تقبّل الله منك')
                  : context.sakinahLabel('يمكنك العودة في وقت يناسبك'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, color: p.heading),
            ),
            Text(
              context.tr(
                'sakinah.elapsed',
                args: {'count': _sNumber(context, session.elapsed.inSeconds)},
              ),
            ),
          ],
        ),
        tinted: true,
      ),
      _sPanel(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _managedSakinahText(
                widget.controller,
                widget.path,
                'closing_dua',
                sakinahClosingDuas[widget.path],
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 24,
                height: 1.9,
                color: p.tealHeading,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _managedSakinahText(
                widget.controller,
                widget.path,
                'closing_source',
                sakinahClosingSources[widget.path],
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 11, height: 1.7),
            ),
          ],
        ),
      ),
      for (final key in _managedSakinahList(
        widget.controller,
        widget.path,
        'verses',
        sakinahVerses[widget.path],
      ))
        _sPanel(
          context,
          Column(
            children: [
              Text(
                repo.byKey[key]!.text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'AmiriQuran',
                  fontSize: 25,
                  height: 1.9,
                  color: p.heading,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'search.verse',
                  args: {
                    'name': context.tr(
                      'quran.surah.${repo.byKey[key]!.surah}',
                      fallback: repo.surah(repo.byKey[key]!.surah).name,
                    ),
                    'ayah': _sNumber(context, repo.byKey[key]!.ayah),
                  },
                ),
                style: TextStyle(color: p.muted),
              ),
            ],
          ),
        ),
      Text(
        !widget.record
            ? context.sakinahLabel('لم تحفظ هذه الجلسة حسب اختيارك.')
            : _saved
            ? context.sakinahLabel('حُفظت الجلسة في سجلك.')
            : _saving
            ? context.sakinahLabel('جارٍ حفظ الجلسة…')
            : context.sakinahLabel(_error ?? ''),
      ),
      if (_error != null)
        TextButton(
          onPressed: _saving
              ? null
              : () {
                  _error = null;
                  unawaited(_save());
                },
          child: Text(context.sakinahLabel('إعادة محاولة الحفظ')),
        ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.sakinahLabel('تم')),
      ),
    ];
  }
}

class _BreathingCircle extends CustomPainter {
  const _BreathingCircle(this.dark, this.expansion);
  final bool dark;
  final double expansion;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide / 2 - 2) * expansion;
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF2A8C82).withValues(alpha: dark ? .22 : .12),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF2A8C82).withValues(alpha: dark ? .65 : .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_BreathingCircle old) =>
      old.expansion != expansion || old.dark != dark;
}
