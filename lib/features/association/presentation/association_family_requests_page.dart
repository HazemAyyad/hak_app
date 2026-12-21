import 'package:flutter/material.dart';
import '../data/association_portal_repository.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import 'association_labels.dart';
import 'association_sweet_alert.dart';
import 'association_guard.dart';

class AssociationFamilyRequestsPage extends StatefulWidget {
  const AssociationFamilyRequestsPage({super.key, required this.repository});
  final AssociationPortalRepository repository;

  @override
  State<AssociationFamilyRequestsPage> createState() =>
      _AssociationFamilyRequestsPageState();
}

class _AssociationFamilyRequestsPageState
    extends State<AssociationFamilyRequestsPage> {
  List<dynamic>? _requests;
  String? _error;
  bool _busy = false;
  String tr(String ar, String en) =>
      associationEnglishSelected(context) ? en : ar;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await widget.repository.read('profile/family-requests');
      if (mounted)
        setState(() {
          _requests = result['items'] as List;
          _error = null;
        });
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _submit() async {
    var name = '', identity = '', relation = '';
    final key = GlobalKey<FormState>();
    final values = await showAssociationActionSheet<Map<String, dynamic>>(
      context,
      title: tr('إضافة فرد أسرة', 'Add a family member'),
      content: (ctx) => Form(
        key: key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              onChanged: (value) => name = value,
              decoration: InputDecoration(
                labelText: tr('الاسم الكامل', 'Full name'),
              ),
              validator: (v) => v == null || v.trim().isEmpty
                  ? tr('مطلوب', 'Required')
                  : null,
            ),
            TextFormField(
              onChanged: (value) => identity = value,
              decoration: InputDecoration(
                labelText: tr('رقم الهوية', 'National ID'),
              ),
              keyboardType: TextInputType.number,
              validator: (v) =>
                  v == null || !RegExp(r'^[0-9٠-٩۰-۹]{9}$').hasMatch(v.trim())
                  ? tr('أدخل 9 أرقام', 'Enter 9 digits')
                  : null,
            ),
            TextFormField(
              onChanged: (value) => relation = value,
              decoration: InputDecoration(
                labelText: tr('صلة القرابة', 'Relationship'),
              ),
              validator: (v) => v == null || v.trim().isEmpty
                  ? tr('مطلوب', 'Required')
                  : null,
            ),
          ],
        ),
      ),
      actions: (ctx) => [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('إلغاء', 'Cancel')),
        ),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate())
              Navigator.pop(ctx, {
                'full_name': name.trim(),
                'national_id': identity.trim(),
                'relation': relation.trim(),
              });
          },
          child: Text(tr('إرسال للمراجعة', 'Submit for review')),
        ),
      ],
    );
    if (values == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await widget.repository.command(
        'POST',
        'profile/family-requests',
        values,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['queued'] == true
                ? tr('حُفظ للمزامنة', 'Queued for synchronization')
                : tr('تم إرسال الطلب', 'Request submitted'),
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.repository.session,
    account: widget.repository.store.account,
    child: Scaffold(
      appBar: AppBar(
        title: Text(tr('طلبات إضافة أفراد الأسرة', 'Family member requests')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: const Icon(Icons.person_add),
            label: Text(tr('إضافة فرد أسرة', 'Add a family member')),
          ),
          if (_busy || (_requests == null && _error == null))
            const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          for (final item in _requests ?? [])
            Card(
              child: ListTile(
                title: Text('${item['record']['full_name']}'),
                subtitle: Text(
                  '${item['record']['relation']}\n${switch (item['status']) {
                    'approved' => tr('معتمد', 'Approved'),
                    'rejected' => tr('مرفوض', 'Rejected'),
                    _ => tr('قيد المراجعة', 'Pending review'),
                  }}${item['reason'] == null ? '' : '\n${item['reason']}'}',
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
