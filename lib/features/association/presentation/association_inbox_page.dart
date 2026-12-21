import 'association_labels.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../app_refresh.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import '../data/association_portal_repository.dart';
import 'association_attachment_page.dart';
import 'association_guard.dart';
import 'association_portal_page.dart';
import 'association_conversations_page.dart';
import 'association_invitations_page.dart';
import 'association_profile_page.dart';

class AssociationInboxPage extends StatefulWidget {
  const AssociationInboxPage({
    super.key,
    required this.session,
    this.notificationId,
  });
  final AppSession session;
  final int? notificationId;
  @override
  State<AssociationInboxPage> createState() => _AssociationInboxPageState();
}

class _AssociationInboxPageState extends State<AssociationInboxPage> {
  AssociationPortalRepository? _repository;
  Map<String, dynamic>? _data;
  String? _error;
  int _page = 1;
  String _readStatus = '';
  bool _loading = true, _opened = false;
  bool _pullRefreshing = false;
  late final owner = '${widget.session.profile?['id']}';
  @override
  void initState() {
    super.initState();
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
      await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _load({bool fromPull = false}) async {
    if (fromPull && (_loading || _repository == null)) return;
    setState(() {
      _loading = true;
      _pullRefreshing = fromPull;
      _error = null;
    });
    try {
      await _repository!.syncReceipts();
      final data = await _repository!.read(
        'inbox?page=$_page${_readStatus.isEmpty ? '' : '&read_status=$_readStatus'}',
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _pullRefreshing = false;
      });
      if (!_opened && widget.notificationId != null) {
        _opened = true;
        await _show(widget.notificationId!);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
          _pullRefreshing = false;
        });
      }
    }
  }

  Future<void> _show(int id) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AssociationGuard(
          session: widget.session,
          account: owner,
          requireAssociation: false,
          child: AssociationInboxDetail(
            repository: _repository!,
            notificationId: id,
          ),
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  void dispose() {
    unawaited(_repository?.store.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.session,
    account: owner,
    requireAssociation: false,
    child: Scaffold(
      appBar: AppBar(
        title: const AssociationText('إشعارات حسابي'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading || _repository == null ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AppRefreshRegion(
        onRefresh: () => _load(fromPull: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final filter in const {
                  '': 'الكل',
                  'unread': 'غير مقروءة',
                  'read': 'مقروءة',
                }.entries)
                  ChoiceChip(
                    label: AssociationText(filter.value),
                    selected: _readStatus == filter.key,
                    onSelected: _loading || _repository == null
                        ? null
                        : (_) {
                            setState(() {
                              _readStatus = filter.key;
                              _page = 1;
                              _data = null;
                            });
                            unawaited(_load());
                          },
                  ),
              ],
            ),
            if (_loading && !_pullRefreshing)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            if (_error != null) Text(_error!),
            if (_data?['_cached_at'] != null)
              const AssociationText(
                'آخر إشعارات محفوظة — تتحدث الحالة عند الاتصال.',
              ),
            if (!_loading && (_data?['items'] as List? ?? []).isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: AssociationText('لا توجد إشعارات لهذا الحساب.'),
              ),
            for (final row in _data?['items'] as List? ?? [])
              Card(
                color: row['opened_at'] == null
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                child: ListTile(
                  title: Text('${row['title']}'),
                  subtitle: Text(
                    row['status'] == 'withdrawn'
                        ? 'سُحب الإشعار'
                        : row['confirmed_at'] != null
                        ? 'تم تأكيد الاستلام'
                        : row['requires_confirmation'] == true ||
                              row['requires_confirmation'] == 1
                        ? 'يحتاج تأكيد استلامك'
                        : '${row['created_at']}',
                  ),
                  leading: Icon(
                    row['opened_at'] != null
                        ? Icons.mark_email_read_outlined
                        : Icons.notifications_outlined,
                  ),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => _show(row['id'] as int),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: _page > 1 && !_loading
                      ? () {
                          _page--;
                          unawaited(_load());
                        }
                      : null,
                  child: const AssociationText('السابق'),
                ),
                TextButton(
                  onPressed: _data?['has_more'] == true && !_loading
                      ? () {
                          _page++;
                          unawaited(_load());
                        }
                      : null,
                  child: const AssociationText('التالي'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class AssociationInboxDetail extends StatefulWidget {
  const AssociationInboxDetail({
    super.key,
    required this.repository,
    required this.notificationId,
  });
  final AssociationPortalRepository repository;
  final int notificationId;
  @override
  State<AssociationInboxDetail> createState() => _AssociationInboxDetailState();
}

class _AssociationInboxDetailState extends State<AssociationInboxDetail> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _pending = false, _busy = false;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await widget.repository.read(
        'inbox/${widget.notificationId}',
      );
      final pending = (await widget.repository.store.queue(authority: 'portal'))
          .any(
            (row) =>
                row['path'] == 'inbox/${widget.notificationId}/acknowledge' &&
                row['input']['action'] == 'confirmed',
          );
      if (!mounted) return;
      setState(() {
        _data = data;
        _pending = pending;
      });
      if (data['status'] != 'withdrawn' && data['opened_at'] == null) {
        await widget.repository.acknowledge(widget.notificationId, 'opened');
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.acknowledge(
        widget.notificationId,
        'confirmed',
      );
      if (mounted) {
        setState(() {
          if (result['queued'] == true) {
            _pending = true;
          } else {
            _data!['confirmed_at'] = result['confirmed_at'];
          }
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link() async {
    final link = _data!['link'] as Map;
    if (link['type'] == 'profile') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              AssociationProfilePage(session: widget.repository.session),
        ),
      );
      return;
    }
    if (link['type'] == 'event' || link['type'] == 'receipt') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => AssociationInvitationsPage(
            session: widget.repository.session,
            invitationId: link['invitation_id'] as int?,
          ),
        ),
      );
      return;
    }
    if (link['type'] == 'thread') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => AssociationCommunicationPage(
            session: widget.repository.session,
            module: 'support',
            threadId: link['id'] as int,
            staff: widget.repository.session.admin,
          ),
        ),
      );
      return;
    }
    if (link['type'] == 'form' ||
        link['type'] == 'submission' && link['form_id'] != null) {
      final id = link['type'] == 'form' ? link['id'] : link['form_id'];
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => AssociationGuard(
            session: widget.repository.session,
            account: widget.repository.store.account,
            child: AssociationPortalFormPage(
              repository: widget.repository,
              formId: id as int,
            ),
          ),
        ),
      );
    } else if (link['type'] == 'home') {
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${_data?['title'] ?? 'الإشعار'}')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_data == null && _error == null)
          const Center(child: CircularProgressIndicator()),
        if (_data != null) ...[
          Text(
            '${_data!['title']}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          Text(
            _data!['status'] == 'withdrawn'
                ? 'سحبت الإدارة هذا الإشعار.'
                : '${_data!['body'] ?? ''}',
          ),
          if (_data!['image'] != null)
            TextButton.icon(
              onPressed: () => openAssociationAttachment(
                context,
                widget.repository.session,
                '${_data!['image']}',
              ),
              icon: const Icon(Icons.image_outlined),
              label: const AssociationText('عرض الصورة المرفقة'),
            ),
          const SizedBox(height: 24),
          if (_data!['status'] != 'withdrawn' &&
              (_data!['requires_confirmation'] == true ||
                  _data!['requires_confirmation'] == 1))
            FilledButton.icon(
              onPressed: _data!['confirmed_at'] != null || _pending || _busy
                  ? null
                  : _confirm,
              icon: const Icon(Icons.done_all),
              label: Text(
                _data!['confirmed_at'] != null
                    ? 'تم تأكيد الاستلام'
                    : _pending
                    ? 'التأكيد محفوظ بانتظار الاتصال'
                    : 'تأكيد استلام الإشعار',
              ),
            ),
          if (_data!['link'] is Map &&
              [
                'home',
                'form',
                'submission',
                'thread',
                'event',
                'receipt',
                'profile',
              ].contains(_data!['link']['type']))
            TextButton.icon(
              onPressed: _link,
              icon: const Icon(Icons.open_in_new),
              label: const AssociationText('فتح الصفحة المرتبطة'),
            ),
        ],
      ],
    ),
  );
}
