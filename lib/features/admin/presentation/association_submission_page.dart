import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../association/presentation/association_questions.dart';
import '../../association/presentation/association_attachment_page.dart';
import '../data/association_repository.dart';
import 'admin_workspace_page.dart' show workspaceError;

class AssociationSubmissionPage extends StatefulWidget {
  const AssociationSubmissionPage({
    super.key,
    required this.repository,
    required this.metadata,
    required this.record,
  });
  final AssociationRepository repository;
  final Map<String, dynamic> metadata, record;
  @override
  State<AssociationSubmissionPage> createState() =>
      _AssociationSubmissionPageState();
}

class _AssociationSubmissionPageState extends State<AssociationSubmissionPage> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late final _answers = Map<String, dynamic>.from(
    widget.record['answers'] as Map,
  );
  late final _fields = [
    for (final raw in widget.record['form_snapshot']['fields'] as List)
      Map<String, dynamic>.from(raw as Map),
  ];
  final _opened = <String>{};
  String _status = 'approved';
  bool _busy = false, _uploading = false, _editing = false;
  String? _error;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get review =>
      (widget.metadata['actions'] as List? ?? []).contains('review');

  Future<String?> _upload(String field) async {
    final file = await openFile();
    if (file == null) return null;
    var state = await widget.repository.upload(
      file,
      'submissions',
      field,
      recordId: widget.record['id'] as int,
    );
    for (
      var attempt = 0;
      attempt < 120 && state['status'] != 'complete';
      attempt++
    ) {
      if (!mounted) return null;
      if (state['status'] == 'failed') {
        throw StateError('Attachment processing failed');
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return null;
      state = await widget.repository.read(
        'transfers/${state['id']}',
        cache: false,
      );
    }
    if (state['status'] != 'complete') {
      throw StateError('Attachment processing pending');
    }
    return '${state['upload']['url']}';
  }

  Future<void> _save(bool edit) async {
    if (_busy || _uploading) return;
    if (edit && !_form.currentState!.validate()) return;
    if ((edit || _status != 'approved') && _reason.text.trim().length < 3) {
      setState(() => _error = 'أدخل سببًا واضحًا للإجراء.');
      return;
    }
    if (!edit && _status == 'correction_requested' && _opened.isEmpty) {
      setState(() => _error = 'اختر الحقول التي تسمح للمستفيد بتصحيحها.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.submit(
        edit ? 'PUT' : 'POST',
        'records/submissions/${widget.record['id']}${edit ? '' : '/action'}',
        {
          'expected_revision': widget.record['_revision'],
          'reason': _reason.text.trim(),
          if (edit)
            'answers': _answers
          else ...{
            'action': 'review',
            'status': _status,
            'editable_fields': _opened.toList(),
          },
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const AssociationText('مراجعة طلب خدمة')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${widget.record['form_snapshot']['title']}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (widget.record['beneficiary'] is Map)
            Text(
              '${widget.record['beneficiary']['full_name']} · ${widget.record['beneficiary']['national_id']}',
            ),
          Text(
            'حالة الطلب: ${const {'submitted': 'قيد المراجعة', 'approved': 'مقبول', 'rejected': 'مرفوض', 'correction_requested': 'بانتظار التصحيح'}[widget.record['status']] ?? widget.record['status']}',
          ),
          if (widget.record['submission_location'] is Map)
            Text(
              'موقع الإرسال: ${widget.record['submission_location']['latitude']}، ${widget.record['submission_location']['longitude']}',
            ),
          const SizedBox(height: 20),
          if (widget.metadata['can_edit'] == true)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('تعديل الإجابات بواسطة الموظف'),
              value: _editing,
              onChanged: _busy || _uploading
                  ? null
                  : (value) => setState(() => _editing = value),
            ),
          AssociationQuestions(
            fields: _fields,
            answers: _answers,
            enabled: _editing && !_busy,
            onChanged: (key, value) => setState(() => _answers[key] = value),
            upload: _upload,
            openAttachment: (value) => openAssociationAttachment(
              context,
              widget.repository.session,
              value,
              administration: true,
            ),
            onBusy: (value) => setState(() => _uploading = value),
            onError: (error) => setState(() => _error = workspaceError(error)),
          ),
          if (review && !_editing) ...[
            AssociationSearchableSelect<String>(
              initialValue: _status,
              decoration: const InputDecoration(
                label: AssociationText("قرار المراجعة"),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'approved',
                  child: AssociationText('قبول'),
                ),
                DropdownMenuItem(
                  value: 'rejected',
                  child: AssociationText('رفض'),
                ),
                DropdownMenuItem(
                  value: 'correction_requested',
                  child: AssociationText('طلب تصحيح حقول محددة'),
                ),
              ],
              onChanged: (value) => setState(() => _status = value!),
            ),
            if (_status == 'correction_requested')
              for (final field in _fields)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${field['label']}'),
                  value: _opened.contains(field['key']),
                  onChanged: (value) => setState(() {
                    value == true
                        ? _opened.add(field['key'] as String)
                        : _opened.remove(field['key']);
                  }),
                ),
          ],
          if (review || _editing)
            TextField(
              controller: _reason,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                label: AssociationText("سبب الإجراء / رسالة للمستفيد"),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_editing || review)
            FilledButton(
              onPressed: _busy || _uploading ? null : () => _save(_editing),
              child: Text(
                _busy
                    ? 'جارٍ الحفظ…'
                    : _editing
                    ? 'حفظ تعديل الإجابات'
                    : 'اعتماد القرار',
              ),
            ),
        ],
      ),
    ),
  );
}
