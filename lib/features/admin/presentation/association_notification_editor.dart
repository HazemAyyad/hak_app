import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/time_picker_12h.dart';
import '../../association/presentation/association_attachment_page.dart';
import '../data/association_repository.dart';
import 'admin_workspace_page.dart' show workspaceError, workspaceConfirm;
import 'association_audience_editor.dart';
import 'association_records_page.dart';
import 'association_copy_preference.dart';

class AssociationNotificationEditor extends StatefulWidget {
  const AssociationNotificationEditor({
    super.key,
    required this.repository,
    required this.metadata,
    required this.record,
  });
  final AssociationRepository repository;
  final Map<String, dynamic> metadata, record;
  @override
  State<AssociationNotificationEditor> createState() =>
      _AssociationNotificationEditorState();
}

class _AssociationNotificationEditorState
    extends State<AssociationNotificationEditor> {
  final _form = GlobalKey<FormState>();
  late Map<String, dynamic> _record = {...widget.record};
  late final _title = TextEditingController(
    text: _record['title'] as String? ?? '',
  );
  late final _body = TextEditingController(
    text: _record['body'] as String? ?? '',
  );
  late final _first = TextEditingController(
    text: '${_record['first_reminder_minutes'] ?? 60}',
  );
  late final _interval = TextEditingController(
    text: '${_record['reminder_interval_minutes'] ?? 1440}',
  );
  late final _count = TextEditingController(
    text: '${_record['reminder_count'] ?? 0}',
  );
  late Map<String, dynamic> _filter = Map<String, dynamic>.from(
    (_record['audience'] as Map?)?['filter'] as Map? ?? {},
  );
  late List<int> _accounts = List<int>.from(
    (_record['audience'] as Map?)?['account_ids'] as List? ?? [],
  );
  late String _kind =
      (_record['audience'] as Map?)?['kind'] as String? ?? 'beneficiaries';
  late bool _confirm =
      _record['requires_confirmation'] == true ||
      _record['requires_confirmation'] == 1;
  late String? _scheduled = _record['scheduled_at'] as String?,
      _image = _record['image'] as String?;
  late String _linkType =
      (_record['link'] as Map?)?['type'] as String? ?? 'home';
  late int? _linkId = (_record['link'] as Map?)?['id'] as int?;
  String? _error;
  bool _busy = false, _dirty = false, _leaving = false;
  bool _copySentText = false;
  int? get id => (_record['id'] as num?)?.toInt();
  bool get editable =>
      (_record['status'] ?? 'draft') == 'draft' &&
      (id == null
          ? widget.metadata['can_create'] == true
          : widget.metadata['can_edit'] == true);
  bool get canSend =>
      (widget.metadata['actions'] as List? ?? []).contains('send');
  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _first.dispose();
    _interval.dispose();
    _count.dispose();
    super.dispose();
  }

  void _change() => setState(() => _dirty = true);

  Map<String, dynamic> _input() => {
    'title': _title.text.trim(),
    'body': _body.text.trim(),
    'image': _image,
    'link': {'type': _linkType, if (_linkId != null) 'id': _linkId},
    'audience': {
      'kind': _kind,
      'filter': _kind == 'beneficiaries' ? _filter : <String, dynamic>{},
      if (_accounts.isNotEmpty) 'account_ids': _accounts,
    },
    'scheduled_at': _scheduled,
    'requires_confirmation': _confirm,
    'first_reminder_minutes': _confirm ? int.tryParse(_first.text) : null,
    'reminder_interval_minutes': _confirm ? int.tryParse(_interval.text) : null,
    'reminder_count': _confirm ? int.tryParse(_count.text) ?? 0 : 0,
  };

  Future<bool> _save({bool leave = true}) async {
    if (_busy || !_form.currentState!.validate()) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.submit(
        id == null ? 'POST' : 'PUT',
        'records/notifications${id == null ? '' : '/$id'}',
        {
          'record': _input(),
          if (id != null) 'expected_revision': _record['_revision'],
        },
      );
      if (!mounted) return false;
      if (result['queued'] == true) {
        _leaving = true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: AssociationText(
              'حُفظت المسودة للمزامنة. افتحها بعد الاتصال لمعاينة المستلمين وإرسالها.',
            ),
          ),
        );
        Navigator.pop(context, true);
        return false;
      }
      setState(() {
        _record = Map<String, dynamic>.from(result['record'] as Map);
        _dirty = false;
      });
      if (leave) {
        _leaving = true;
        Navigator.pop(context, true);
      }
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    if (_busy) return;
    if ((id == null || _dirty) && !await _save(leave: false)) return;
    if (!mounted || id == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final preview = await widget.repository.session.adminRequest(
        'POST',
        'association/notifications/$id/preview',
      );
      if (!mounted) return;
      final acknowledged = <int>{};
      final included = List<int>.from(
        preview['included_flagged_ids'] as List? ?? [],
      );
      final people = {
        for (final row in preview['flagged']['included'] as List? ?? [])
          row['id'] as int: row as Map,
      };
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: const AssociationText('معاينة الإشعار والمستلمين'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${preview['record']['title']}',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text('${preview['record']['body']}'),
                    const Divider(),
                    Text('المستلمون: ${preview['recipient_count']}'),
                    Text(
                      'أشخاص عليهم ملاحظات ضمن الفلاتر: ${preview['flagged']['count']}',
                    ),
                    if (_scheduled != null) Text('موعد الإرسال: $_scheduled'),
                    for (final person in preview['sample'] as List? ?? [])
                      Text(
                        '• ${person['full_name'] ?? person['name'] ?? 'حساب ${person['id']}'}',
                      ),
                    if (included.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: AssociationText(
                          'يلزم تأكيد إدراج كل شخص مستثنى من منع الإرسال:',
                        ),
                      ),
                    for (final person in included)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${people[person]?['full_name'] ?? 'مستفيد رقم $person'}',
                        ),
                        subtitle: Text(
                          '${people[person]?['blocked_reason'] ?? 'توجد ملاحظة أو استثناء مسجل لهذا الشخص. راجع ملفه قبل الإدراج.'}',
                        ),
                        value: acknowledged.contains(person),
                        onChanged: (value) => update(() {
                          value == true
                              ? acknowledged.add(person)
                              : acknowledged.remove(person);
                        }),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const AssociationText('إلغاء'),
              ),
              FilledButton(
                onPressed:
                    (preview['recipient_count'] as num) > 0 &&
                        included.every(acknowledged.contains)
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: const AssociationText('تأكيد الإرسال'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true || !mounted) return;
      final result = await widget.repository
          .submit('POST', 'records/notifications/$id/action', {
            'action': 'send',
            'expected_revision': preview['record']['_revision'],
            'preview_id': preview['preview_id'],
            'flagged_ack_ids': acknowledged.toList(),
          });
      if (mounted &&
          widget.repository.current &&
          result['queued'] != true &&
          _copySentText) {
        await Clipboard.setData(
          ClipboardData(
            text: '${preview['record']['title']}\n${preview['record']['body']}',
          ),
        );
      }
      if (mounted) {
        _leaving = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['queued'] == true
                  ? 'حُفظ طلب الإرسال للمزامنة. إذا انتهت المعاينة سيحتاج مراجعة جديدة.'
                  : 'أُضيف الإشعار إلى طابور الإرسال.',
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _imageFile() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var state = await widget.repository.upload(
        file,
        'notifications',
        'image',
        recordId: id,
      );
      for (
        var attempt = 0;
        attempt < 120 && state['status'] != 'complete';
        attempt++
      ) {
        if (!mounted) return;
        if (state['status'] == 'failed') {
          throw StateError('Image processing failed');
        }
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!mounted) return;
        state = await widget.repository.read(
          'transfers/${state['id']}',
          cache: false,
        );
      }
      if (state['status'] != 'complete') {
        throw StateError('Image processing pending');
      }
      if (mounted) {
        setState(() {
          _image = '${state['upload']['url']}';
          _dirty = true;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${workspaceError(error)} اختر الملف نفسه لاستكمال الرفع.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(String key) async {
    final filter = key != 'accounts';
    final rows = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: filter ? 'beneficiaries' : 'app-accounts',
        forModule: 'notifications',
        multiple: true,
        selected: filter
            ? List<int>.from(_filter['include_flagged_ids'] as List? ?? [])
            : _accounts,
      ),
    );
    if (rows == null || !mounted) return;
    if (filter &&
        !await workspaceConfirm(
          context,
          'إدراج مستفيدين مستثنين',
          'سيتطلب إرسال الإشعار تأكيدًا منفصلًا لكل شخص تختاره هنا بعد مراجعة ملاحظاته.',
        )) {
      return;
    }
    if (mounted) {
      setState(() {
        final ids = [for (final row in rows) row['id'] as int];
        filter ? _filter['include_flagged_ids'] = ids : _accounts = ids;
        _dirty = true;
      });
    }
  }

  Future<void> _schedule() async {
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime(2100),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker12h(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduled = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ).toUtc().toIso8601String();
      _dirty = true;
    });
  }

  Future<void> _withdraw() async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const AssociationText('سحب الإشعار'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(
            label: AssociationText("سبب السحب *"),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const AssociationText('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().length >= 3) Navigator.pop(ctx, true);
            },
            child: const AssociationText('سحب الإشعار'),
          ),
        ],
      ),
    );
    final explanation = reason.text;
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository
          .submit('POST', 'records/notifications/$id/action', {
            'action': 'withdraw',
            'expected_revision': _record['_revision'],
            'reason': explanation,
          });
      if (mounted) {
        _leaving = true;
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty || _leaving,
    onPopInvokedWithResult: (didPop, _) async {
      if (!didPop &&
          !_busy &&
          await workspaceConfirm(
            context,
            'مغادرة المسودة',
            'مغادرة التغييرات غير المحفوظة؟',
          ) &&
          context.mounted) {
        setState(() => _leaving = true);
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(title: const AssociationText('الإشعار الموجه')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            TextFormField(
              controller: _title,
              enabled: editable && !_busy,
              decoration: const InputDecoration(
                label: AssociationText("عنوان الإشعار *"),
              ),
              validator: (value) =>
                  value?.trim().isNotEmpty == true ? null : 'العنوان مطلوب',
              onChanged: (_) => _change(),
            ),
            TextFormField(
              controller: _body,
              enabled: editable && !_busy,
              minLines: 3,
              maxLines: 10,
              decoration: const InputDecoration(
                label: AssociationText("نص الإشعار بالعربية *"),
              ),
              validator: (value) =>
                  value?.trim().isNotEmpty == true ? null : 'النص مطلوب',
              onChanged: (_) => _change(),
            ),
            const SizedBox(height: 16),
            if (_image != null)
              TextButton.icon(
                onPressed: () => openAssociationAttachment(
                  context,
                  widget.repository.session,
                  _image!,
                  administration: true,
                ),
                icon: const Icon(Icons.image_outlined),
                label: const AssociationText('معاينة الصورة'),
              ),
            if (editable)
              OutlinedButton.icon(
                onPressed: _busy ? null : _imageFile,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const AssociationText('إضافة أو تغيير الصورة'),
              ),
            const SizedBox(height: 16),
            AssociationSearchableSelect<String>(
              initialValue: _kind,
              decoration: const InputDecoration(
                label: AssociationText("المستلمون"),
              ),
              items: [
                for (final entry in const {
                  'beneficiaries': 'المستفيدون',
                  'staff': 'الموظفون',
                  'religious': 'حسابات المحتوى الديني',
                  'all': 'جميع حسابات التطبيق',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: editable
                  ? (value) => setState(() {
                      _kind = value!;
                      _accounts = [];
                      _dirty = true;
                    })
                  : null,
            ),
            if (_kind == 'beneficiaries') ...[
              AssociationAudienceEditor(
                repository: widget.repository,
                forModule: 'notifications',
                value: _filter,
                enabled: editable,
                onChanged: (value) => setState(() {
                  _filter = value;
                  _dirty = true;
                }),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const AssociationText('مستفيدون مستثنون من منع الإرسال'),
                subtitle: Text(
                  '${(_filter['include_flagged_ids'] as List? ?? []).length} شخص — يحتاج كل منهم تأكيدًا عند الإرسال',
                ),
                trailing: const Icon(Icons.warning_amber),
                onTap: editable ? () => _pick('flagged') : null,
              ),
            ],
            if (_kind != 'beneficiaries')
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const AssociationText('تحديد حسابات بعينها'),
                subtitle: Text(
                  _accounts.isEmpty
                      ? 'جميع حسابات المجموعة المختارة'
                      : '${_accounts.length} حساب',
                ),
                trailing: const Icon(Icons.people_outline),
                onTap: editable ? () => _pick('accounts') : null,
              ),
            AssociationSearchableSelect<String>(
              initialValue: _linkType,
              decoration: const InputDecoration(
                label: AssociationText("الصفحة التي يفتحها الإشعار"),
              ),
              items: [
                for (final entry in const {
                  'home': 'الرئيسية',
                  'event': 'فعالية',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                if (!['home', 'event'].contains(_linkType))
                  DropdownMenuItem(
                    value: _linkType,
                    child: const AssociationText('رابط داخلي محفوظ'),
                  ),
              ],
              onChanged: editable
                  ? (value) => setState(() {
                      _linkType = value!;
                      _linkId = null;
                      _dirty = true;
                    })
                  : null,
            ),
            if (_linkType == 'event')
              ListTile(
                title: const AssociationText('اختيار الفعالية'),
                subtitle: Text(
                  _linkId == null ? 'لم تُحدد' : 'فعالية رقم $_linkId',
                ),
                onTap: editable
                    ? () async {
                        final rows =
                            await showModalBottomSheet<
                              List<Map<String, dynamic>>
                            >(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => AssociationLookupSheet(
                                repository: widget.repository,
                                module: 'events',
                                forModule: 'notifications',
                                multiple: false,
                                selected: _linkId == null ? [] : [_linkId!],
                              ),
                            );
                        if (rows?.isNotEmpty == true && mounted) {
                          setState(() {
                            _linkId = rows!.first['id'] as int;
                            _dirty = true;
                          });
                        }
                      }
                    : null,
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('موعد الإرسال'),
              subtitle: Text(_scheduled ?? 'بعد التأكيد مباشرة'),
              onTap: editable ? _schedule : null,
              trailing: editable && _scheduled != null
                  ? IconButton(
                      onPressed: () => setState(() {
                        _scheduled = null;
                        _dirty = true;
                      }),
                      icon: const Icon(Icons.clear),
                    )
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('طلب تأكيد الاستلام'),
              value: _confirm,
              onChanged: editable
                  ? (value) => setState(() {
                      _confirm = value;
                      _dirty = true;
                    })
                  : null,
            ),
            if (_confirm)
              for (final entry in {
                _first: 'أول تذكير بعد — دقائق',
                _interval: 'الفاصل بين التذكيرات — دقائق',
                _count: 'عدد التذكيرات',
              }.entries)
                TextFormField(
                  controller: entry.key,
                  enabled: editable,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: entry.value),
                  validator: (value) => int.tryParse(value ?? '') == null
                      ? 'أدخل رقمًا صحيحًا'
                      : null,
                  onChanged: (_) => _change(),
                ),
            if (widget.metadata['stats'] is Map) ...[
              const Divider(),
              for (final entry in const {
                'total': 'المستلمون',
                'provider_accepted': 'قبله مزود الإرسال',
                'device_delivered': 'وصل للتطبيق',
                'opened': 'فُتح',
                'confirmed': 'أكد الاستلام',
                'failed_attempts': 'محاولات فاشلة',
              }.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value),
                  trailing: Text('${widget.metadata['stats'][entry.key]}'),
                ),
            ],
            const SizedBox(height: 20),
            if (editable)
              OutlinedButton(
                onPressed: _busy ? null : () => _save(),
                child: const AssociationText('حفظ مسودة'),
              ),
            if (canSend && (_record['status'] ?? 'draft') == 'draft')
              AssociationCopyPreference(
                repository: widget.repository,
                enabled: !_busy,
                onChanged: (value) => _copySentText = value,
              ),
            if (canSend && (_record['status'] ?? 'draft') == 'draft')
              FilledButton.icon(
                onPressed: _busy ? null : _send,
                icon: const Icon(Icons.preview_outlined),
                label: const AssociationText('معاينة المستلمين والإرسال'),
              ),
            if (id != null &&
                _record['status'] != 'withdrawn' &&
                (widget.metadata['actions'] as List? ?? []).contains(
                  'withdraw',
                ))
              TextButton(
                onPressed: _busy ? null : _withdraw,
                child: const AssociationText('سحب الإشعار وإيقاف التذكيرات'),
              ),
          ],
        ),
      ),
    ),
  );
}
