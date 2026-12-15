import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../account/data/app_session.dart';
import '../data/association_repository.dart';
import '../data/association_store.dart';
import 'admin_workspace_home.dart';
import 'admin_workspace_page.dart' show workspaceError, workspaceConfirm;
import 'association_records_page.dart';
import 'association_scan_page.dart';
import 'association_system_page.dart';
import 'association_report_page.dart';
import '../../association/presentation/association_guard.dart';
import '../../association/presentation/association_conversations_page.dart';

class AssociationWorkspace extends StatefulWidget {
  const AssociationWorkspace({
    super.key,
    required this.session,
    required this.links,
  });
  final AppSession session;
  final List<AdminWorkspaceLink> links;
  @override
  State<AssociationWorkspace> createState() => _AssociationWorkspaceState();
}

class _AssociationWorkspaceState extends State<AssociationWorkspace>
    with WidgetsBindingObserver {
  AssociationRepository? _repository;
  Map<String, dynamic>? _manifest, _summary;
  String? _error;
  bool _loading = false;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  Future<void> _open() async {
    if (!widget.session.can('association.enter') ||
        _repository != null ||
        _loading) {
      return;
    }
    _loading = true;
    try {
      final store = await AssociationStore.open(
        '${widget.session.profile?['id']}',
      );
      if (!mounted) {
        await store.close();
        return;
      }
      _repository = AssociationRepository(widget.session, store)
        ..addListener(_changed);
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          unawaited(_repository?.sync());
        }
      });
      await _load();
      unawaited(_repository!.sync());
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final repo = _repository;
    if (repo == null || !repo.current) return;
    try {
      final manifest = await repo.read('manifest');
      if (!mounted || !repo.current) return;
      setState(() {
        _manifest = manifest;
        _error = null;
      });
      final summary = await repo.read('overview');
      if (mounted && repo.current) {
        setState(() {
          _manifest = manifest;
          _summary = summary;
          _error = null;
        });
      }
    } catch (error) {
      if (!mounted || !repo.current) return;
      final data = error is DioException ? error.response?.data : null;
      final message = data is Map ? data['message'] : null;
      setState(() {
        if (error is DioException &&
            [401, 403].contains(error.response?.statusCode)) {
          _manifest = null;
          _summary = null;
        }
        _error = switch (message) {
          'association_scope_required' =>
            'يحتاج حسابك إلى نطاق فئات في الجمعية.',
          'association_migration_required' =>
            'تهيئة بيانات الجمعية على الخادم غير مكتملة.',
          'association_access_denied' =>
            'خدمات الجمعية غير متاحة لهذا الحساب أو غير مفعّلة.',
          _ => workspaceError(error),
        };
      });
    }
  }

  @override
  void didUpdateWidget(covariant AssociationWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_repository == null) unawaited(_open());
    if (!widget.session.can('association.enter')) {
      _manifest = null;
      _summary = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_repository?.sync());
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _repository?.removeListener(_changed);
    _repository?.dispose();
    unawaited(_repository?.store.close());
    super.dispose();
  }

  void _push(Widget child) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AssociationGuard(
        session: widget.session,
        account: _repository!.store.account,
        admin: true,
        child: child,
      ),
    ),
  );
  IconData _icon(String module) => switch (module) {
    'scan' => Icons.qr_code_scanner,
    'events' => Icons.event_outlined,
    'beneficiaries' => Icons.people_outline,
    'requests' => Icons.fact_check_outlined,
    'forms' => Icons.description_outlined,
    'notifications' => Icons.notifications_outlined,
    'team' => Icons.admin_panel_settings_outlined,
    'chat' => Icons.forum_outlined,
    'support' => Icons.headset_mic_outlined,
    'accounts' => Icons.smartphone_outlined,
    'audit' => Icons.history,
    _ => Icons.folder_open_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final repo = _repository;
    final canEnter = widget.session.can('association.enter');
    final links = [...widget.links];
    if (repo != null && repo.current) {
      for (final raw in _manifest?['modules'] as List? ?? []) {
        final module = Map<String, dynamic>.from(raw as Map);
        final id = module['id'] as String;
        if (!widget.session.can('association.$id.view')) continue;
        final actions = List<String>.from(module['actions'] as List? ?? []);
        final title =
            '${associationEnglishSelected(context) ? module['title_en'] ?? module['title'] : module['title']}';
        void open({bool create = false}) => _push(
          ['chat', 'support'].contains(id)
              ? AssociationCommunicationPage(
                  session: widget.session,
                  module: id,
                  administration: repo,
                )
              : ['attendance', 'deliveries'].contains(id)
              ? AssociationScanPage(
                  repository: repo,
                  mode: id == 'deliveries' ? 'delivery' : 'attendance',
                )
              : [
                  'sessions',
                  'settings',
                  'usage',
                  'audit',
                  'scan-history',
                ].contains(id)
              ? AssociationSystemPage(
                  repository: repo,
                  module: id,
                  title: title,
                )
              : AssociationRecordsPage(
                  repository: repo,
                  module: id,
                  title: title,
                  createOnOpen: create,
                ),
        );
        links.add(
          AdminWorkspaceLink(
            id: 'association:$id',
            title: title,
            subtitle: 'عرض السجلات ومتابعة الإجراءات حسب صلاحياتك',
            group: 'الجمعية',
            icon: _icon('${module['home_module']}'),
            area: AdminWorkspaceArea.management,
            space: '${module['space']}',
            homeModule: '${module['home_module']}',
            onTap: open,
            onCreate: actions.contains('create')
                ? () => open(create: true)
                : null,
            createLabel: actions.contains('create') ? 'إضافة $title' : null,
          ),
        );
        if (actions.contains('export')) {
          links.add(
            AdminWorkspaceLink(
              id: 'association:report:$id',
              title: 'تقرير $title',
              subtitle: 'التصفية والتصدير',
              group: 'تقارير الجمعية',
              icon: Icons.bar_chart_outlined,
              area: AdminWorkspaceArea.management,
              space: 'association',
              homeModule: 'reports',
              onTap: () => _push(
                AssociationReportPage(
                  repository: repo,
                  module: id,
                  title: 'تقرير $title',
                ),
              ),
            ),
          );
        }
      }
      if (_manifest != null) {
        links.add(
          AdminWorkspaceLink(
            id: 'association:sync',
            title: 'العمليات المعلقة والمزامنة',
            subtitle: '${repo.pending} عملية محفوظة على هذا الجهاز',
            group: 'المزامنة',
            icon: Icons.sync,
            area: AdminWorkspaceArea.management,
            space: 'administration',
            homeModule: 'sync',
            onTap: () => _push(AssociationQueuePage(repository: repo)),
          ),
        );
      }
    }
    return AdminWorkspaceHome(
      links: links,
      associationAccess: canEnter,
      onSignOut: () async {
        final navigator = Navigator.of(context);
        if (!await workspaceConfirm(
              context,
              associationText(context, 'تسجيل الخروج'),
              associationText(context, 'هل تريد تسجيل الخروج؟'),
            ) ||
            !mounted) {
          return;
        }
        await widget.session.logout();
        if (navigator.mounted && widget.session.profile == null) {
          navigator.popUntil((r) => r.isFirst);
        }
      },
      summary: {
        'بانتظار إجراء': _summary?['pending_requests'],
        if (links.any(
          (link) =>
              ['association:chat', 'association:support'].contains(link.id),
        ))
          'محادثات وتذاكر': _summary?['open_threads'],
        if (repo != null) 'عمليات معلقة': repo.pending,
      },
      status:
          _error ??
          repo?.syncError ??
          (_loading
              ? 'جارٍ تحميل بيانات الجمعية…'
              : !canEnter && widget.session.can('team.manage')
              ? 'هذه الجلسة لا تملك صلاحية إدارة الجمعية.'
              : _manifest?['_cached_at'] != null ||
                    _summary?['_cached_at'] != null
              ? 'تعرض آخر بيانات محفوظة. ستُراجع العمليات عند استعادة الاتصال.'
              : null),
      onRefresh: canEnter && !_loading
          ? () {
              if (repo == null) {
                unawaited(_open());
              } else {
                unawaited(_load());
                unawaited(repo.sync());
              }
            }
          : null,
    );
  }
}

class AssociationQueuePage extends StatefulWidget {
  const AssociationQueuePage({super.key, required this.repository});
  final AssociationRepository repository;
  @override
  State<AssociationQueuePage> createState() => _AssociationQueuePageState();
}

class _AssociationQueuePageState extends State<AssociationQueuePage> {
  List<Map<String, dynamic>> _rows = [];
  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_load);
    unawaited(_load());
  }

  Future<void> _load() async {
    final rows = await widget.repository.store.queue();
    if (mounted) setState(() => _rows = rows);
  }

  @override
  void dispose() {
    widget.repository.removeListener(_load);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const AssociationText('طابور المزامنة'),
      actions: [
        IconButton(
          onPressed: widget.repository.syncing ? null : widget.repository.sync,
          tooltip: 'المزامنة الآن',
          icon: const Icon(Icons.sync),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const AssociationText(
          'العمليات محفوظة لهذا الحساب على الجهاز. لا تُحتسب العملية في الخادم إلا بعد نجاح المزامنة. التعارضات تبقى للمراجعة.',
        ),
        if (_rows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: AssociationText('لا توجد عمليات معلقة.'),
          ),
        for (final row in _rows)
          Card(
            child: ListTile(
              title: Text(
                row['state'] == 'conflict' ? 'تحتاج مراجعة' : 'بانتظار الاتصال',
              ),
              subtitle: Text('${row['created_at']}'),
              leading: Icon(
                row['state'] == 'conflict'
                    ? Icons.warning_amber
                    : Icons.schedule,
              ),
              onTap: () => _review(row),
            ),
          ),
      ],
    ),
  );

  Future<void> _review(Map<String, dynamic> row) async {
    final input = Map<String, dynamic>.from(row['input'] as Map);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const AssociationText('مراجعة العملية المحفوظة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (input['record'] is Map)
                for (final value in (input['record'] as Map).entries)
                  if (!'${value.key}'.contains('password'))
                    Text('${value.key}: ${value.value}'),
              if (input['invitation_id'] != null)
                Text('رقم الدعوة: ${input['invitation_id']}'),
              if (input['reason'] != null) Text('السبب: ${input['reason']}'),
              const SizedBox(height: 12),
              const AssociationText(
                'افتح أحدث نسخة من السجل لمقارنة التغيير قبل إرساله مجددًا. يمكنك الاحتفاظ بهذه العملية إلى حين مراجعتها.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const AssociationText('احتفاظ'),
          ),
          TextButton(
            onPressed: () async {
              await widget.repository.store.remove(row['id'] as String);
              await widget.repository.refreshCount();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const AssociationText('حذف العملية المحلية'),
          ),
        ],
      ),
    );
  }
}
