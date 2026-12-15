import 'association_labels.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart'
    show workspaceError, workspaceConfirm;
import '../data/association_portal_repository.dart';
import 'association_guard.dart';
import 'association_formats.dart';

class AssociationPendingPage extends StatefulWidget {
  const AssociationPendingPage({super.key, required this.session});
  final AppSession session;
  @override
  State<AssociationPendingPage> createState() => _AssociationPendingPageState();
}

class _AssociationPendingPageState extends State<AssociationPendingPage>
    with WidgetsBindingObserver {
  late final owner = '${widget.session.profile?['id']}';
  AssociationPortalRepository? _repository;
  List<Map<String, dynamic>> _rows = [];
  bool _busy = true;
  String? _error;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store = await AssociationStore.open(owner);
      if (!mounted) {
        await store.close();
        return;
      }
      _repository = AssociationPortalRepository(widget.session, store);
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            !_busy) {
          unawaited(_load());
        }
      });
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final repo = _repository;
    if (repo == null || !repo.current) return;
    final rows = await repo.store.queue(authority: 'portal');
    if (mounted && repo.current) setState(() => _rows = rows);
  }

  Future<void> _sync() async {
    if (_busy || _repository == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _repository!.syncReceipts();
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_repository?.store.close());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_sync());
  }

  String _title(String path) => path == 'profile'
      ? 'تعديل ملفي لدى الجمعية'
      : path.startsWith('inbox/')
      ? 'تأكيد إشعار'
      : path.startsWith('invitations/')
      ? 'الرد على دعوة'
      : path.contains('/messages')
      ? 'رسالة محادثة'
      : path.startsWith('support')
      ? 'طلب دعم'
      : 'عملية في حسابي';
  String _display(dynamic value) => value is List
      ? value.map(_display).join('، ')
      : value is Map
      ? value.entries.map((e) => '${e.key}: ${_display(e.value)}').join('\n')
      : '$value';
  Future<void> _review(Map<String, dynamic> row) async {
    final input = Map<String, dynamic>.from(row['input'] as Map);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => AssociationGuard(
        session: widget.session,
        account: owner,
        requireAssociation: false,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _title('${row['path']}'),
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  row['state'] == 'conflict'
                      ? 'تحتاج هذه العملية مراجعة. افتح أحدث نسخة من الملف أو المحادثة قبل إعادة إدخال التعديل.'
                      : 'تنتظر تأكيد المزامنة. قد يكون الطلب وصل إلى الخادم؛ إعادة المزامنة تستخدم رقم العملية نفسه.',
                ),
                const SizedBox(height: 12),
                for (final entry in input.entries.where(
                  (e) => ![
                    'operation_id',
                    'expected_revision',
                    'client_id',
                  ].contains(e.key),
                ))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SelectableText(_display(entry.value)),
                  ),
                if (row['state'] == 'conflict')
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            if (!await workspaceConfirm(
                              ctx,
                              'إزالة العملية المحلية',
                              'إزالة النسخة المحلية بعد مراجعتها؟ هذا لا يلغي أي إجراء سبق اعتماده في حسابك.',
                            )) {
                              return;
                            }
                            await _repository!.store.remove(
                              row['id'] as String,
                            );
                            await _load();
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    child: const AssociationText(
                      'إزالة العملية المحلية بعد مراجعتها',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.session,
    account: owner,
    requireAssociation: false,
    child: Scaffold(
      appBar: AppBar(
        title: const AssociationText('عملياتي المعلقة'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _sync,
            tooltip: 'المزامنة الآن',
            icon: const Icon(Icons.sync),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _sync,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const AssociationText(
              'العمليات محفوظة ومشفرة لهذا الحساب على هذا الجهاز. تبقى التعديلات المتعارضة للمراجعة.',
            ),
            if (_busy)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (!_busy && _rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: AssociationText('لا توجد عمليات معلقة.'),
              ),
            for (final row in _rows)
              Card(
                child: ListTile(
                  leading: Icon(
                    row['state'] == 'conflict'
                        ? Icons.warning_amber
                        : Icons.schedule,
                  ),
                  title: Text(_title('${row['path']}')),
                  subtitle: Text(
                    '${row['state'] == 'conflict' ? 'تحتاج مراجعة' : 'بانتظار المزامنة'} · ${associationDateTime(context, row['created_at'])}',
                  ),
                  onTap: () => _review(row),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
