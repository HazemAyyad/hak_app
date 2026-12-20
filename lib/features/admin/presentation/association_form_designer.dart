import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'dart:async';
import '../../../core/localization/time_picker_12h.dart';
import 'package:flutter/material.dart';
import '../../association/presentation/association_questions.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import '../data/association_repository.dart';
import 'association_records_page.dart';
import 'association_audience_editor.dart';
import 'admin_workspace_page.dart' show workspaceError, workspaceConfirm;

class AssociationFormDesigner extends StatefulWidget {
  const AssociationFormDesigner({
    super.key,
    required this.repository,
    required this.metadata,
    required this.record,
  });
  final AssociationRepository repository;
  final Map<String, dynamic> metadata, record;
  @override
  State<AssociationFormDesigner> createState() =>
      _AssociationFormDesignerState();
}

class _AssociationFormDesignerState extends State<AssociationFormDesigner> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.record['title'] as String? ?? '',
  );
  late final _titleEn = TextEditingController(
    text: widget.record['title_en'] as String? ?? '',
  );
  late final _description = TextEditingController(
    text: widget.record['description'] as String? ?? '',
  );
  late final _capacity = TextEditingController(
    text: '${widget.record['capacity'] ?? ''}',
  );
  late final List<Map<String, dynamic>> _fields = [
    for (final raw in widget.record['fields'] as List? ?? [])
      Map<String, dynamic>.from(raw as Map),
  ];
  late final Map<String, dynamic> _audience = Map<String, dynamic>.from(
    widget.record['audience'] as Map? ?? {},
  );
  late List<int> _review = List<int>.from(
    widget.record['review_categories'] as List? ?? [],
  );
  late bool _location =
      widget.record['requires_location'] == true ||
      widget.record['requires_location'] == 1;
  late String _status = widget.record['status'] as String? ?? 'draft';
  late String? _opens = widget.record['opens_at'] as String?,
      _closes = widget.record['closes_at'] as String?;
  bool _busy = false, _dirty = false, _leaving = false;
  String? _error;
  bool get editable => widget.record['id'] == null
      ? widget.metadata['can_create'] == true
      : widget.metadata['can_edit'] == true;
  @override
  void dispose() {
    _title.dispose();
    _titleEn.dispose();
    _description.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _field([int? index]) async {
    final old = index == null ? null : _fields[index];
    final label = TextEditingController(text: old?['label'] as String? ?? '');
    final english = TextEditingController(
      text: old?['label_en'] as String? ?? '',
    );
    final options = TextEditingController(
      text: (old?['options'] as List? ?? []).join('\n'),
    );
    var type = old?['type'] as String? ?? 'text';
    var required = old?['required'] == true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(index == null ? 'إضافة حقل' : 'تعديل الحقل'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: label,
                  decoration: const InputDecoration(
                    label: AssociationText("اسم الحقل بالعربية *"),
                  ),
                ),
                TextField(
                  controller: english,
                  decoration: const InputDecoration(
                    label: AssociationText("اسم الحقل بالإنجليزية"),
                  ),
                ),
                AssociationSearchableSelect<String>(
                  initialValue: type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    label: AssociationText("نوع الإجابة"),
                  ),
                  items: [
                    for (final value in [
                      'text',
                      'textarea',
                      'number',
                      'date',
                      'select',
                      'multiselect',
                      'image',
                      'file',
                      'location',
                    ])
                      DropdownMenuItem(
                        value: value,
                        child: Text(associationFieldType(value)),
                      ),
                  ],
                  onChanged: (value) => update(() => type = value!),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const AssociationText('حقل مطلوب'),
                  value: required,
                  onChanged: (value) => update(() => required = value),
                ),
                if (['select', 'multiselect'].contains(type))
                  TextField(
                    controller: options,
                    minLines: 3,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      label: AssociationText("الخيارات — كل خيار في سطر"),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const AssociationText('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (label.text.trim().isEmpty ||
                    ['select', 'multiselect'].contains(type) &&
                        options.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const AssociationText('اعتماد الحقل'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && mounted) {
      final field = {
        'key': old?['key'] ?? 'field_${operationId().replaceAll('-', '')}',
        'label': label.text.trim(),
        'label_en': english.text.trim(),
        'type': type,
        'required': required,
        if (['select', 'multiselect'].contains(type))
          'options': options.text
              .split('\n')
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .toSet()
              .toList(),
      };
      setState(() {
        index == null ? _fields.add(field) : _fields[index] = field;
        _dirty = true;
      });
    }
    label.dispose();
    english.dispose();
    options.dispose();
  }

  Future<void> _categories(bool audience) async {
    final selected = audience
        ? List<int>.from(_audience['category_ids'] as List? ?? [])
        : _review;
    final picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: 'categories',
        forModule: 'forms',
        multiple: true,
        selected: selected,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        final ids = [for (final row in picked) row['id'] as int];
        audience ? _audience['category_ids'] = ids : _review = ids;
        _dirty = true;
      });
    }
  }

  Future<void> _when(bool opening) async {
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker12h(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null || !mounted) return;
    final value = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    ).toUtc().toIso8601String();
    setState(() {
      opening ? _opens = value : _closes = value;
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_fields.isEmpty) {
      setState(() => _error = 'أضف حقلًا واحدًا على الأقل.');
      return;
    }
    if (_status == 'published' &&
        !await workspaceConfirm(
          context,
          'نشر نموذج الخدمة',
          'سيظهر النموذج للفئات المستهدفة حسب فترة إتاحته. راجع الحقول والسعة قبل التأكيد.',
        )) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = widget.record['id'];
      final result = await widget.repository.submit(
        id == null ? 'POST' : 'PUT',
        'records/forms${id == null ? '' : '/$id'}',
        {
          'record': {
            'title': _title.text.trim(),
            'title_en': _titleEn.text.trim(),
            'description': _description.text.trim(),
            'description_en': widget.record['description_en'],
            'fields': _fields,
            'audience': _audience,
            'review_categories': _review,
            'status': _status,
            'opens_at': _opens,
            'closes_at': _closes,
            'capacity': int.tryParse(_capacity.text),
            'requires_location': _location,
          },
          if (id != null) 'expected_revision': widget.record['_revision'],
        },
      );
      if (mounted) {
        _leaving = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['queued'] == true
                  ? 'حُفظ النموذج للمزامنة.'
                  : 'تم حفظ النموذج.',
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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty || _leaving,
    onPopInvokedWithResult: (didPop, _) async {
      if (!didPop &&
          await workspaceConfirm(
            context,
            'مغادرة النموذج',
            'مغادرة التغييرات غير المحفوظة؟',
          ) &&
          context.mounted) {
        setState(() => _leaving = true);
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: const AssociationText('تصميم نموذج خدمة'),
        actions: [
          IconButton(
            tooltip: 'معاينة النموذج',
            icon: const Icon(Icons.visibility_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(_title.text)),
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: AssociationQuestions(
                      fields: _fields,
                      answers: const {},
                      onChanged: (_, _) {},
                      enabled: false,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: editable
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _busy ? null : _save,
                  child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ النموذج'),
                ),
              ),
            )
          : null,
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            TextFormField(
              controller: _title,
              enabled: editable,
              decoration: const InputDecoration(
                label: AssociationText("عنوان النموذج بالعربية *"),
              ),
              validator: (value) =>
                  value?.trim().isNotEmpty == true ? null : 'العنوان مطلوب',
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextFormField(
              controller: _titleEn,
              enabled: editable,
              decoration: const InputDecoration(
                label: AssociationText("العنوان بالإنجليزية"),
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            TextFormField(
              controller: _description,
              enabled: editable,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                label: AssociationText("تعليمات للمستفيد"),
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: 24),
            AssociationText(
              'الحقول',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (var index = 0; index < _fields.length; index++)
              Card(
                child: ListTile(
                  title: Text('${_fields[index]['label']}'),
                  subtitle: Text(
                    '${associationFieldType('${_fields[index]['type']}')} · ${_fields[index]['required'] == true ? 'مطلوب' : 'اختياري'}',
                  ),
                  onTap: editable ? () => _field(index) : null,
                  trailing: editable
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'تحريك لأعلى',
                              onPressed: index > 0
                                  ? () => setState(() {
                                      final field = _fields.removeAt(index);
                                      _fields.insert(index - 1, field);
                                      _dirty = true;
                                    })
                                  : null,
                              icon: const Icon(Icons.arrow_upward, size: 18),
                            ),
                            IconButton(
                              tooltip: 'حذف الحقل',
                              onPressed: () => setState(() {
                                _fields.removeAt(index);
                                _dirty = true;
                              }),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ],
                        )
                      : null,
                ),
              ),
            if (editable)
              OutlinedButton.icon(
                onPressed: () => _field(),
                icon: const Icon(Icons.add),
                label: const AssociationText('إضافة حقل'),
              ),
            const SizedBox(height: 24),
            AssociationAudienceEditor(
              repository: widget.repository,
              forModule: 'forms',
              value: _audience,
              enabled: editable,
              onChanged: (value) => setState(() {
                _audience
                  ..clear()
                  ..addAll(value);
                _dirty = true;
              }),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('فئات الموظفين المراجعين'),
              subtitle: Text('${_review.length} فئة'),
              trailing: const Icon(Icons.chevron_left),
              onTap: editable ? () => _categories(false) : null,
            ),
            AssociationSearchableSelect<String>(
              initialValue: _status,
              decoration: const InputDecoration(
                label: AssociationText("حالة النموذج"),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'draft',
                  child: AssociationText('مسودة'),
                ),
                DropdownMenuItem(
                  value: 'published',
                  child: AssociationText('منشور'),
                ),
                DropdownMenuItem(
                  value: 'closed',
                  child: AssociationText('مغلق'),
                ),
              ],
              onChanged: editable
                  ? (value) => setState(() {
                      _status = value!;
                      _dirty = true;
                    })
                  : null,
            ),
            TextFormField(
              controller: _capacity,
              enabled: editable,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                label: AssociationText("السعة — فارغ دون حد"),
              ),
              validator: (value) =>
                  value != null &&
                      value.isNotEmpty &&
                      (int.tryParse(value) ?? 0) < 1
                  ? 'أدخل سعة أكبر من صفر'
                  : null,
              onChanged: (_) => setState(() => _dirty = true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('موعد بدء الاستقبال'),
              subtitle: Text(_opens ?? 'متاح مباشرة'),
              onTap: editable ? () => _when(true) : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('موعد إغلاق الاستقبال'),
              subtitle: Text(_closes ?? 'دون موعد إغلاق'),
              onTap: editable ? () => _when(false) : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText(
                'الموقع الجغرافي إلزامي عند الإرسال النهائي',
              ),
              subtitle: const AssociationText(
                'يلتقط التطبيق موقع الإرسال الفعلي بعد إذن المستفيد.',
              ),
              value: _location,
              onChanged: editable
                  ? (value) => setState(() {
                      _location = value;
                      _dirty = true;
                    })
                  : null,
            ),
          ],
        ),
      ),
    ),
  );
}
