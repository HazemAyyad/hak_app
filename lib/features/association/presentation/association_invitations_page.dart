import 'association_labels.dart';
import 'association_sweet_alert.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import 'package:url_launcher/url_launcher.dart';
import '../data/association_portal_repository.dart';
import 'association_guard.dart';

class AssociationInvitationsPage extends StatefulWidget {
  const AssociationInvitationsPage({
    super.key,
    required this.session,
    this.invitationId,
  });
  final AppSession session;
  final int? invitationId;
  @override
  State<AssociationInvitationsPage> createState() =>
      _AssociationInvitationsPageState();
}

class _AssociationInvitationsPageState
    extends State<AssociationInvitationsPage> {
  AssociationPortalRepository? _repository;
  Map<String, dynamic>? _data;
  String? _error;
  int _page = 1;
  bool _loading = true, _opened = false;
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

  Future<void> _load() async {
    try {
      await _repository!.syncReceipts();
      final data = await _repository!.read('invitations?page=$_page');
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
      if (!_opened && widget.invitationId != null) {
        _opened = true;
        await _show(widget.invitationId!);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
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
          child: AssociationInvitationDetail(
            repository: _repository!,
            invitationId: id,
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
    child: Scaffold(
      appBar: AppBar(
        title: const AssociationText('دعواتي واستفادتي'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _repository == null ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_loading)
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
            const AssociationText('آخر بيانات محفوظة من الدعوات.'),
          if (!_loading && (_data?['items'] as List? ?? []).isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: AssociationText('لا توجد دعوات مسجّلة لك حاليًا.'),
            ),
          for (final row in _data?['items'] as List? ?? [])
            Card(
              child: ListTile(
                title: Text('${row['event']?['name'] ?? 'دعوة سابقة'}'),
                subtitle: Text(
                  row['receipt'] != null
                      ? 'تم استلام المساعدة'
                      : row['state']?['withdrawn_at'] != null
                      ? 'سُحبت الدعوة'
                      : '${row['event']?['date'] ?? ''} · ${row['event']?['location'] ?? ''}',
                ),
                leading: Icon(
                  row['receipt'] != null
                      ? Icons.inventory_2_outlined
                      : Icons.event_available_outlined,
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _show(row['id'] as int),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _page > 1
                    ? () {
                        _page--;
                        unawaited(_load());
                      }
                    : null,
                child: const AssociationText('السابق'),
              ),
              TextButton(
                onPressed: _data?['has_more'] == true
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
  );
}

class AssociationInvitationDetail extends StatefulWidget {
  const AssociationInvitationDetail({
    super.key,
    required this.repository,
    required this.invitationId,
  });
  final AssociationPortalRepository repository;
  final int invitationId;
  @override
  State<AssociationInvitationDetail> createState() =>
      _AssociationInvitationDetailState();
}

class _AssociationInvitationDetailState
    extends State<AssociationInvitationDetail> {
  Map<String, dynamic>? _data;
  final _comment = TextEditingController();
  int _rating = 5;
  bool _busy = false;
  String? _pendingResponse;
  String? _error;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await widget.repository.syncReceipts();
      final data = await widget.repository.read(
        'invitations/${widget.invitationId}',
      );
      final queued = await widget.repository.store.queue(authority: 'portal');
      final reply = queued
          .where(
            (row) =>
                row['path'] == 'invitations/${widget.invitationId}/action' &&
                row['state'] != 'conflict' &&
                [
                  'will_attend',
                  'declined',
                ].contains((row['input'] as Map?)?['action']),
          )
          .firstOrNull;
      if (mounted) {
        setState(() {
          _error = null;
          _data = data;
          _pendingResponse = data['state']?['response'] == null
              ? ((reply?['input'] as Map?)?['action'] as String?)
              : null;
          _rating = (data['state']?['rating'] as num?)?.toInt() ?? 5;
          _comment.text = data['state']?['comment'] as String? ?? '';
        });
      }
      if (data['state']?['opened_at'] == null) {
        await widget.repository.command(
          'POST',
          'invitations/${widget.invitationId}/action',
          {'action': 'opened'},
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _action(String action) async {
    if (action == 'will_attend' || action == 'declined') {
      final yes = await confirmAssociationAction(
        context,
        title: associationText(
          context,
          action == 'will_attend' ? 'تأكيد الحضور' : 'تأكيد الاعتذار',
        ),
        message: associationText(
          context,
          'الرد نهائي ولا يمكنك تغييره بعد التأكيد.',
        ),
        confirmLabel: associationText(context, 'تأكيد'),
        cancelLabel: associationText(context, 'رجوع'),
        icon: Icons.event_available_outlined,
      );
      if (!mounted || !yes) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.command(
        'POST',
        'invitations/${widget.invitationId}/action',
        {
          'action': action,
          if (action == 'rate') ...{
            'rating': _rating,
            'comment': _comment.text.trim(),
          },
        },
      );
      if (!mounted) return;
      if (result['queued'] == true) {
        if (action == 'will_attend' || action == 'declined') {
          setState(() => _pendingResponse = action);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: AssociationText('حُفظ الرد للمزامنة عند الاتصال.'),
          ),
        );
      } else {
        setState(
          () => _data = Map<String, dynamic>.from(result['record'] as Map),
        );
        await widget.repository.store.cache(
          'portal:invitations/${widget.invitationId}',
          _data!,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${_data?['event']?['name'] ?? 'تفاصيل الدعوة'}'),
      actions: [
        IconButton(
          onPressed: _busy ? null : _load,
          tooltip: MaterialLocalizations.of(
            context,
          ).refreshIndicatorSemanticLabel,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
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
            '${_data!['event']?['name'] ?? ''}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            '${_data!['event']?['date'] ?? ''} · ${_data!['event']?['time'] ?? ''}',
          ),
          if (('${_data!['event']?['location'] ?? ''}').trim().isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: Text(
                '${_data!['event']['location']} · ${associationText(context, 'فتح الخريطة')}',
              ),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final message = associationText(context, 'تعذر فتح الخريطة');
                try {
                  if (await launchUrl(
                    Uri.https('www.google.com', '/maps/search/', {
                      'api': '1',
                      'query': '${_data!['event']['location']}',
                    }),
                    mode: LaunchMode.externalApplication,
                  )) {
                    return;
                  }
                } catch (_) {}
                if (mounted) {
                  messenger.showSnackBar(SnackBar(content: Text(message)));
                }
              },
            ),
          const SizedBox(height: 20),
          Text('${_data!['message']}'),
          const SizedBox(height: 16),
          Text(
            _data!['state']?['withdrawn_at'] != null
                ? 'سُحبت هذه الدعوة بواسطة الإدارة.'
                : _data!['attended_at'] != null
                ? 'سجّل الموظف حضورك.'
                : 'لم يُسجّل حضور فعلي بعد.',
          ),
          if (_data!['state']?['response'] != null)
            Text(
              'ردك على الدعوة: ${_data!['state']['response'] == 'will_attend' ? 'سأحضر' : 'أعتذر عن الحضور'}',
            ),
          if (_pendingResponse != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync),
                title: const AssociationText('بانتظار المزامنة'),
                subtitle: AssociationText(
                  _pendingResponse == 'will_attend'
                      ? 'سأحضر'
                      : 'أعتذر عن الحضور',
                ),
              ),
            ),
          if (_data!['can_confirm'] == true)
            FilledButton(
              onPressed:
                  _busy || _data!['state']?['receipt_confirmed_at'] != null
                  ? null
                  : () => _action('confirmed'),
              child: Text(
                _data!['state']?['receipt_confirmed_at'] != null
                    ? 'أكدت استلام الدعوة'
                    : 'تأكيد استلام الدعوة',
              ),
            ),
          if (_data!['can_respond'] == true &&
              _pendingResponse == null &&
              _data!['state']?['response'] == null)
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy ? null : () => _action('will_attend'),
                  child: const AssociationText('سأحضر'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _action('declined'),
                  child: const AssociationText('أعتذر عن الحضور'),
                ),
              ],
            ),
          if (_data!['receipt'] is Map)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AssociationText('تم تسليم المساعدة'),
                    Text('${_data!['receipt']['received_at']}'),
                    Text('${_data!['receipt']['message']}'),
                  ],
                ),
              ),
            ),
          if (_data!['can_rate'] == true) ...[
            const Divider(),
            const AssociationText('تقييم الخدمة'),
            Wrap(
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    tooltip: '$star نجوم',
                    onPressed: () => setState(() => _rating = star),
                    icon: Icon(
                      star <= _rating ? Icons.star : Icons.star_border,
                    ),
                  ),
              ],
            ),
            TextField(
              controller: _comment,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                label: AssociationText("تعليقك — اختياري"),
              ),
            ),
            TextButton(
              onPressed: _busy ? null : () => _action('rate'),
              child: const AssociationText('حفظ التقييم'),
            ),
          ],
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
        ],
      ],
    ),
  );
}
