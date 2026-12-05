import '../../../app_loading.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/device/haq_vibration.dart';
import 'package:flutter/scheduler.dart';
import '../../../app_appearance.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import '../../religious_activity/data/activity_controller.dart';
import '../../religious_activity/data/activity_models.dart';
import '../../religious_content/data/religious_controller.dart';
import '../data/breathing_session.dart';
import '../data/sakinah_record.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/presentation/reading_duration_badge.dart';
import '../../../core/localization/ui_text.dart';

part 'sakinah_session_page.dart';

String _managedSakinahText(
  ReligiousController controller,
  int index,
  String field,
  String fallback,
) =>
    controller.managedContent?.sakinah[sakinahPaths[index]]?[field]
        as String? ??
    fallback;
List<String> _managedSakinahList(
  ReligiousController controller,
  int index,
  String field,
  List<dynamic> fallback,
) => controller.managedContent?.sakinah[sakinahPaths[index]]?[field] is List
    ? List<String>.from(
        controller.managedContent!.sakinah[sakinahPaths[index]]![field] as List,
      )
    : fallback.cast<String>();

String _sNumber(BuildContext context, num value) =>
    LocalizationScope.maybeOf(context)?.formats.number(value) ??
    value.toString();
String _sMinutes(BuildContext context, int count) =>
    LocalizationScope.maybeOf(context)?.pluralText('sakinah.minutes', count) ??
    '$count ${count == 1 ? 'دقيقة' : 'دقائق'}';

class SakinahPage extends StatefulWidget {
  const SakinahPage({super.key, required this.controller, this.monotonicClock});
  final ReligiousController controller;
  final Duration Function()? monotonicClock;
  @override
  State<SakinahPage> createState() => _SakinahPageState();
}

class _SakinahPageState extends State<SakinahPage> {
  ReligiousActivityController? _activity;
  String? _scope;
  GlobalKey<NavigatorState> _navigator = GlobalKey();
  final _routes = RouteObserver<ModalRoute<dynamic>>();
  late Future<ReligiousActivityController> _load = _prepare();
  Future<ReligiousActivityController> _prepare() async {
    final activity = await widget.controller.activity;
    if (!mounted) throw StateError('Closed');
    _activity = activity;
    _scope = activity.scope;
    activity.removeListener(_account);
    activity.addListener(_account);
    return activity;
  }

  void _account() {
    if (!mounted || _scope == _activity?.scope) return;
    setState(() {
      _scope = _activity?.scope;
      _navigator = GlobalKey();
    });
  }

  @override
  void dispose() {
    _activity?.removeListener(_account);
    super.dispose();
  }

  Iterable<int> get _publishedPathIndices {
    final paths = widget.controller.managedContent?.sakinah;
    return paths == null
        ? Iterable<int>.generate(sakinahPaths.length)
        : paths.entries
              .where((entry) => entry.value['published'] != false)
              .map((entry) => sakinahPaths.indexOf(entry.key));
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: FutureBuilder<ReligiousActivityController>(
      future: _load,
      builder: (context, snapshot) {
        final activity = snapshot.data;
        if (activity == null) {
          return Scaffold(
            appBar: AppBar(title: Text(context.sakinahLabel('سكينة'))),
            body: Center(
              child: snapshot.hasError
                  ? TextButton(
                      onPressed: () => setState(() => _load = _prepare()),
                      child: Text(
                        context.sakinahLabel('تعذّر فتح سكينة؛ أعد المحاولة'),
                      ),
                    )
                  : const AppLoadingSkeleton(),
            ),
          );
        }
        return NavigatorPopHandler<Object?>(
          onPopWithResult: (_) => _navigator.currentState?.maybePop(),
          child: Navigator(
            key: _navigator,
            observers: [_routes],
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => _SakinahLayout(
                  title: context.sakinahLabel('سكينة'),
                  subtitle: context.sakinahLabel('لحظات من الطمأنينة'),
                  onBack: () => Navigator.of(this.context).pop(),
                  children: [
                    for (final i in _publishedPathIndices)
                      _sPanel(
                        context,
                        ListTile(
                          dense: true,
                          minVerticalPadding: 6,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            context.sakinahLabel(
                              _managedSakinahText(
                                widget.controller,
                                i,
                                'name',
                                sakinahNames[i],
                              ),
                            ),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppPalette.of(context).heading,
                            ),
                          ),
                          subtitle: Text(
                            context.sakinahLabel(
                              _managedSakinahText(
                                widget.controller,
                                i,
                                'tagline',
                                sakinahTaglines[i],
                              ),
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: AppPalette.of(context).muted,
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => _SakinahSetup(
                                controller: widget.controller,
                                activity: activity,
                                scope: _scope!,
                                path: i,
                                routes: _routes,
                                clock: widget.monotonicClock,
                              ),
                            ),
                          ),
                        ),
                        compact: true,
                      ),
                    Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        context.sakinahLabel(
                          'تنفّس بهدوء، واختر الإيقاع والمدة المناسبين لك.',
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _SakinahHistory(
                            activity: activity,
                            scope: _scope!,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.history),
                      label: Text(context.sakinahLabel('سجل الجلسات')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _SakinahLayout extends StatelessWidget {
  const _SakinahLayout({
    required this.title,
    required this.subtitle,
    required this.children,
    this.onBack,
  });
  final String title, subtitle;
  final List<Widget> children;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.of(context).background,
    appBar: AppBar(
      backgroundColor: AppPalette.of(context).background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        tooltip: context.sakinahLabel('رجوع'),
        onPressed: onBack ?? () => Navigator.maybePop(context),
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text(
        context.sakinahLabel(title),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(
              context.sakinahLabel(subtitle),
              style: TextStyle(
                color: AppPalette.of(context).muted,
                fontSize: 13,
              ),
            ),
          ),
        ...children,
      ],
    ),
  );
}

Widget _sPanel(
  BuildContext context,
  Widget child, {
  bool tinted = false,
  bool compact = false,
}) {
  final p = AppPalette.of(context);
  return Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: EdgeInsets.all(compact ? 8 : 18),
    decoration: BoxDecoration(
      color: tinted ? p.paleTeal : p.surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: p.border),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

class _SakinahSetup extends StatefulWidget {
  const _SakinahSetup({
    required this.controller,
    required this.activity,
    required this.scope,
    required this.path,
    required this.routes,
    this.clock,
  });
  final ReligiousController controller;
  final ReligiousActivityController activity;
  final String scope;
  final int path;
  final RouteObserver<ModalRoute<dynamic>> routes;
  final Duration Function()? clock;
  @override
  State<_SakinahSetup> createState() => _SakinahSetupState();
}

class _SakinahSetupState extends State<_SakinahSetup> {
  int _pattern = 0, _minutes = 1;
  List<int> _custom = [4, 0, 4, 0];
  bool _reduced = false, _haptic = false, _record = true, _starting = false;
  String? _error;
  static const names = [
    'تنفّس الاسترخاء',
    'التنفّس الصندوقي',
    'التنفّس المتناغم',
    'نمط مخصص',
  ];
  @override
  void initState() {
    super.initState();
    try {
      final data =
          jsonDecode(
                widget.controller.quran.preferences!.getString(
                      'sakinah.settings.${widget.scope}',
                    ) ??
                    '{}',
              )
              as Map;
      final pattern = data['pattern'] as int? ?? 0,
          minutes = data['minutes'] as int? ?? 1;
      final custom = List<int>.from(data['custom'] as List? ?? [4, 0, 4, 0]);
      if (custom.length != 4 ||
          pattern < 0 ||
          pattern > 3 ||
          ![1, 3, 5].contains(minutes)) {
        throw const FormatException('Settings');
      }
      BreathingPattern(custom[0], custom[1], custom[2], custom[3]);
      _pattern = pattern;
      _minutes = minutes;
      _custom = custom;
      _reduced = data['reduced'] as bool? ?? false;
      _haptic = data['haptic'] as bool? ?? false;
      _record = data['record'] as bool? ?? true;
    } catch (_) {
      /* Invalid optional preferences never replace the saved value. */
    }
  }

  BreathingPattern get _selected => switch (_pattern) {
    0 => BreathingPattern.relaxing,
    1 => BreathingPattern.box,
    2 => BreathingPattern.coherent,
    _ => BreathingPattern(_custom[0], _custom[1], _custom[2], _custom[3]),
  };
  Future<void> _start() async {
    if (_starting || widget.activity.scope != widget.scope) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final saved = await widget.controller.quran.preferences!.setString(
        'sakinah.settings.${widget.scope}',
        jsonEncode({
          'pattern': _pattern,
          'minutes': _minutes,
          'custom': _custom,
          'reduced': _reduced,
          'haptic': _haptic,
          'record': _record,
        }),
      );
      if (!saved) throw StateError('Preferences');
      if (!mounted || widget.activity.scope != widget.scope) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => _SakinahSessionPage(
            controller: widget.controller,
            activity: widget.activity,
            scope: widget.scope,
            path: widget.path,
            pattern: _selected,
            minutes: _minutes,
            routes: widget.routes,
            reduced: _reduced,
            haptic: _haptic,
            record: _record,
            clock: widget.clock,
          ),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر بدء الجلسة؛ أعد المحاولة');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _SakinahLayout(
    title: context.sakinahLabel(
      _managedSakinahText(
        widget.controller,
        widget.path,
        'name',
        sakinahNames[widget.path],
      ),
    ),
    subtitle: context.sakinahLabel(
      _managedSakinahText(
        widget.controller,
        widget.path,
        'tagline',
        sakinahTaglines[widget.path],
      ),
    ),
    children: [
      Text(
        context.sakinahLabel('إيقاع التنفّس'),
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppPalette.of(context).heading,
        ),
      ),
      const SizedBox(height: 8),
      _sPanel(
        context,
        RadioGroup<int>(
          groupValue: _pattern,
          onChanged: (v) => setState(() => _pattern = v!),
          child: Column(
            children: [
              for (var i = 0; i < names.length; i++) ...[
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<int>(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          context.sakinahLabel(names[i]),
                          style: const TextStyle(fontSize: 14),
                        ),
                        subtitle: Text(
                          i == 0
                              ? context.sakinahLabel('شهيق 4 · حبس 7 · زفير 8')
                              : i == 1
                              ? context.sakinahLabel('4 ثوانٍ لكل مرحلة')
                              : i == 2
                              ? context.sakinahLabel('شهيق 5 · زفير 5')
                              : context.sakinahLabel('اختر مدة كل مرحلة'),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppPalette.of(context).muted,
                          ),
                        ),
                        value: i,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('breathing-info-$i'),
                      tooltip: context.tr(
                        'sakinah.patternInfo',
                        args: {'name': context.sakinahLabel(names[i])},
                      ),
                      icon: const Icon(Icons.info_outline, size: 20),
                      color: AppPalette.of(context).muted,
                      onPressed: () => showDialog<void>(
                        context: context,
                        useRootNavigator: false,
                        builder: (context) => AlertDialog(
                          title: Text(context.sakinahLabel(names[i])),
                          content: Text(
                            context.sakinahLabel(
                              'الترتيب: شهيق، حبس بعد الشهيق، زفير، ثم حبس بعد الزفير. تتجاوز الجلسة أي مرحلة مدتها صفر. المدد بالثواني؛ اختر نمطًا مريحًا ويمكنك الوقف أو الإنهاء في أي وقت.',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(context.sakinahLabel('تم')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (i < names.length - 1)
                  Divider(height: 1, color: AppPalette.of(context).border),
              ],
              if (_pattern == 3) ...[
                for (var step = 0; step < 4; step++)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            context.sakinahLabel('الشهيق'),
                            context.sakinahLabel('حبس بعد الشهيق'),
                            context.sakinahLabel('الزفير'),
                            context.sakinahLabel('حبس بعد الزفير'),
                          ][step],
                        ),
                      ),
                      IconButton(
                        key: ValueKey('breath-minus-$step'),
                        tooltip: context.tr(
                          'sakinah.reduceStep',
                          args: {'number': _sNumber(context, step + 1)},
                        ),
                        onPressed: _custom[step] <= (step.isEven ? 1 : 0)
                            ? null
                            : () => setState(() => _custom[step]--),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('${_custom[step]}'),
                      IconButton(
                        key: ValueKey('breath-plus-$step'),
                        tooltip: context.tr(
                          'sakinah.increaseStep',
                          args: {'number': _sNumber(context, step + 1)},
                        ),
                        onPressed: _custom[step] >= 20
                            ? null
                            : () => setState(() => _custom[step]++),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
        compact: true,
      ),
      _sPanel(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.sakinahLabel('مدة الجلسة'),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final minute in [1, 3, 5])
                  ChoiceChip(
                    label: Text(_sMinutes(context, minute)),
                    selected: _minutes == minute,
                    onSelected: (_) => setState(() => _minutes = minute),
                  ),
              ],
            ),
            SwitchListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.sakinahLabel('تقليل الحركة'),
                style: TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                context.sakinahLabel('يثبّت الدائرة ويوقف التلاشي'),
                style: TextStyle(fontSize: 11),
              ),
              value: _reduced,
              onChanged: (v) => setState(() => _reduced = v),
            ),
            SwitchListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.sakinahLabel('اهتزاز عند تغير المرحلة'),
                style: TextStyle(fontSize: 13),
              ),
              value: _haptic,
              onChanged: (v) => setState(() => _haptic = v),
            ),
            SwitchListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.sakinahLabel('حفظ مدة الجلسة في سجلي'),
                style: TextStyle(fontSize: 13),
              ),
              value: _record,
              onChanged: (v) => setState(() => _record = v),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.sakinahLabel(
                  'الذكر اختياري، والتقدّم يتوقف عند مغادرة الجلسة.',
                ),
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ),
          ],
        ),
        compact: true,
      ),
      if (_error != null) Text(context.sakinahLabel(_error!)),
      FilledButton.icon(
        onPressed: _starting ? null : _start,
        icon: const Icon(Icons.play_arrow),
        label: Text(
          _starting
              ? context.sakinahLabel('جارٍ التحضير…')
              : context.sakinahLabel('ابدأ الجلسة'),
        ),
      ),
    ],
  );
}

class _SakinahHistory extends StatefulWidget {
  const _SakinahHistory({required this.activity, required this.scope});
  final ReligiousActivityController activity;
  final String scope;
  @override
  State<_SakinahHistory> createState() => _SakinahHistoryState();
}

String _historyTitle(String subject) {
  final index = sakinahPaths.indexOf(subject.substring('breathing:'.length));
  return index < 0 ? 'جلسة تنفّس' : sakinahNames[index];
}

class _SakinahHistoryState extends State<_SakinahHistory> {
  late Future<List<ReligiousActivityEvent>> _load = widget.activity.store
      .events(widget.scope);
  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<ReligiousActivityEvent>>(
        future: _load,
        builder: (context, snapshot) {
          final events = snapshot.data ?? [];
          final complete = events
              .where(
                (e) =>
                    e.kind == ActivityKind.complete &&
                    e.subjectId.startsWith('breathing:'),
              )
              .map((e) => e.sessionId)
              .toSet();
          final sessions =
              events
                  .where(
                    (e) =>
                        e.kind == ActivityKind.breathing &&
                        e.subjectId.startsWith('breathing:'),
                  )
                  .toList()
                ..sort((a, b) {
                  final time = b.occurredAt.compareTo(a.occurredAt);
                  return time == 0 ? b.id.compareTo(a.id) : time;
                });
          return _SakinahLayout(
            title: context.sakinahLabel('سجل الجلسات'),
            subtitle: context.sakinahLabel('لحظاتك المحفوظة كما سجّلتها'),
            children: [
              if (snapshot.hasError)
                TextButton(
                  onPressed: () => setState(
                    () => _load = widget.activity.store.events(widget.scope),
                  ),
                  child: Text(
                    context.sakinahLabel('تعذّر فتح السجل؛ أعد المحاولة'),
                  ),
                ),
              if (!snapshot.hasData && !snapshot.hasError)
                const AppLoadingSkeleton(page: false),
              if (snapshot.hasData && sessions.isEmpty)
                Text(context.sakinahLabel('لا توجد جلسات محفوظة بعد.')),
              for (final e in sessions)
                _sPanel(
                  context,
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      complete.contains(e.sessionId)
                          ? Icons.check_circle_outline
                          : Icons.stop_circle_outlined,
                    ),
                    title: Text(
                      context.sakinahLabel(_historyTitle(e.subjectId)),
                    ),
                    subtitle: Text(
                      context.tr(
                        'sakinah.historyEntry',
                        args: {
                          'day': e.day,
                          'count': _sNumber(context, e.amount),
                          'status': context.sakinahLabel(
                            complete.contains(e.sessionId)
                                ? 'مكتملة'
                                : 'انتهت مبكرًا',
                          ),
                        },
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}
