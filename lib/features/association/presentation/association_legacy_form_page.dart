import 'association_searchable_select.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../../app_loading.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import '../data/association_portal_repository.dart';
import 'association_labels.dart';
import 'association_questions.dart';
import 'association_sweet_alert.dart';

String associationLegacyStatus(dynamic status) => switch (status?.toString()) {
  'pending' => 'قيد المراجعة',
  'reviewed' => 'تمت المراجعة',
  'correction_requested' => 'يلزم تصحيح بعض الحقول',
  'approved' ||
  'accepted' ||
  'approved_first' ||
  'approved_second' ||
  'approved_third' => 'مقبول',
  'rejected' || 'rejected_previous' || 'rejected_not_eligible' => 'مرفوض',
  null => 'غير متاح للتقديم الآن',
  _ => 'تم تقديم الطلب',
};

class AssociationLegacyFormPage extends StatefulWidget {
  const AssociationLegacyFormPage({
    super.key,
    required this.repository,
    required this.form,
    required this.title,
  });

  final AssociationPortalRepository repository;
  final String form, title;

  @override
  State<AssociationLegacyFormPage> createState() =>
      _AssociationLegacyFormPageState();
}

class _AssociationLegacyFormPageState extends State<AssociationLegacyFormPage> {
  final _form = GlobalKey<FormState>();
  final _values = <String, dynamic>{};
  final _rows = <String, List<Map<String, dynamic>>>{};
  String? _correctionRevision;
  Map<String, dynamic> _submittedAnswers = {};
  final _locations = <String, List<Map<String, dynamic>>>{};
  List<Map<String, dynamic>> _fields = [], _groups = [], _family = [];
  bool _loading = true, _busy = false, _locating = false, _readOnly = false;
  String? _error;
  String? _status, _reason;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  List<Map<String, dynamic>> _maps(dynamic value) => [
    for (final row in value as List? ?? [])
      Map<String, dynamic>.from(row as Map),
  ];

  String _label(Map<String, dynamic> field) =>
      '${field[associationEnglishSelected(context) ? 'label_en' : 'label']}';

  String _submittedLabel(Map<String, dynamic> field) {
    final value = '${_submittedAnswers[field['key']]}';
    final option = _maps(
      field['options'],
    ).where((item) => '${item['value']}' == value).firstOrNull;
    return option == null ? value : _label(option);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repository.session.associationRequest(
        'GET',
        'legacy-forms/${widget.form}',
      );
      if (!mounted || !widget.repository.current) return;
      final fields = _maps(data['fields']);
      final groups = _maps(data['groups']);
      final family = _maps(data['family']);
      setState(() {
        _fields = fields;
        _submittedAnswers = Map<String, dynamic>.from(
          data['answers'] as Map? ?? {},
        );
        _groups = groups;
        _family = family;
        _values
          ..clear()
          ..addAll(Map<String, dynamic>.from(data['initial'] as Map? ?? {}));
        for (final field in fields.where((field) => field['type'] == 'date')) {
          final key = '${field['key']}';
          if (_values[key] != null)
            _values[key] = '${_values[key]}'.split('T').first;
        }
        _rows.clear();
        for (final group in groups) {
          final key = '${group['key']}';
          final memberGroup = _maps(
            group['fields'],
          ).any((field) => field['key'] == 'family_member_id');
          _rows[key] = memberGroup
              ? [
                  for (final member in family)
                    {'family_member_id': '${member['id']}'},
                ]
              : [if (group['required'] == true) <String, dynamic>{}];
        }
        _readOnly = data['read_only'] == true;
        final form = data['form'] as Map;
        _status = form['status']?.toString();
        _correctionRevision = data['correction_revision'] as String?;
        _reason = form['reason']?.toString();
        _loading = false;
      });
      if (_fields.any((field) => field['key'] == 'governorate_id')) {
        await _loadLocations('governorate_id', 'governorates');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = workspaceError(error);
      });
      await _alert(false, _error!);
    }
  }

  Future<void> _loadLocations(
    String field,
    String level, [
    String? parent,
  ]) async {
    try {
      final query = Uri(
        queryParameters: {'level': level, if (parent != null) 'parent': parent},
      ).query;
      final data = await widget.repository.read(
        'legacy-forms/locations?$query',
      );
      if (!mounted) return;
      if (field == 'city_id' && '${_values['governorate_id']}' != parent ||
          field == 'area_id' && '${_values['city_id']}' != parent)
        return;
      setState(() => _locations[field] = _maps(data['items']));
    } catch (error) {
      if (mounted) await _alert(false, workspaceError(error));
    }
  }

  bool _required(Map<String, dynamic> field, Map<String, dynamic> values) {
    if (field['required'] == true) return true;
    final condition = field['condition'] as Map?;
    if (condition == null) return false;
    final key = '${condition['key']}';
    final actual = key.contains('.*.')
        ? values[key.split('.*.').last]
        : _values[key];
    final canonical = actual == '1'
        ? ['1', 'true']
        : actual == '0'
        ? ['0', 'false']
        : ['$actual'];
    return (condition['values'] as List? ?? []).any(
      (value) => canonical.contains('$value'),
    );
  }

  Future<void> _alert(bool success, String message) =>
      showAssociationSweetAlert(context, success, message);

  String? _validateRequired(bool required, dynamic value) =>
      required && (value == null || '$value'.trim().isEmpty)
      ? (associationEnglishSelected(context) ? 'Required' : 'هذا الحقل مطلوب')
      : null;

  Widget _field(Map<String, dynamic> field, Map<String, dynamic> values) {
    final key = '${field['key']}', type = '${field['type']}';
    final required = _required(field, values);
    final label = '${_label(field)}${required ? ' *' : ''}';
    final decoration = InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    );
    final value = values[key];
    if (type == 'file') {
      return FormField<XFile>(
        initialValue: value is XFile ? value : null,
        validator: (file) => _validateRequired(required, file),
        builder: (state) => InputDecorator(
          decoration: decoration.copyWith(errorText: state.errorText),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  state.value?.name ??
                      (associationEnglishSelected(context)
                          ? 'Choose a file'
                          : 'اختر ملفًا'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'اختيار ملف',
                icon: const Icon(Icons.attach_file),
                onPressed: _busy
                    ? null
                    : () async {
                        try {
                          final file = await openFile(
                            acceptedTypeGroups: const [
                              XTypeGroup(
                                label: 'Images / PDF',
                                extensions: ['jpg', 'jpeg', 'png', 'pdf'],
                              ),
                            ],
                          );
                          if (!mounted || file == null) return;
                          values[key] = file;
                          state.didChange(file);
                        } catch (error) {
                          if (mounted)
                            await _alert(false, workspaceError(error));
                        }
                      },
              ),
              if (state.value != null)
                IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: _busy
                      ? null
                      : () {
                          values.remove(key);
                          state.didChange(null);
                        },
                ),
            ],
          ),
        ),
      );
    }
    if (type == 'location') {
      return FormField<bool>(
        initialValue: _values['latitude'] != null,
        validator: (selected) =>
            required && selected != true ? 'حدد موقعك' : null,
        builder: (state) => InputDecorator(
          decoration: decoration.copyWith(errorText: state.errorText),
          child: Row(
            children: [
              Expanded(
                child: AssociationText(
                  _values['latitude'] == null
                      ? 'تحديد الموقع'
                      : 'تم تحديد الموقع',
                ),
              ),
              if (_locating)
                const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _locating = true);
                          try {
                            final location = await associationDeviceLocation(
                              context,
                            );
                            if (mounted) {
                              setState(() {
                                _values['latitude'] = location['latitude'];
                                _values['longitude'] = location['longitude'];
                              });
                              state.didChange(true);
                            }
                          } catch (error) {
                            if (mounted)
                              await _alert(false, workspaceError(error));
                          } finally {
                            if (mounted) setState(() => _locating = false);
                          }
                        },
                  icon: const Icon(Icons.my_location),
                ),
            ],
          ),
        ),
      );
    }
    if (type == 'lookup' || type == 'select' || type == 'bool') {
      final options = type == 'lookup'
          ? (key == 'family_member_id' ? _family : _locations[key] ?? [])
          : _maps(field['options']);
      final entries = [
        for (final option in options)
          DropdownMenuItem<String>(
            value: '${type == 'lookup' ? option['id'] : option['value']}',
            child: Text(
              '${type == 'lookup' ? option['label'] : option[associationEnglishSelected(context) ? 'label_en' : 'label']}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ];
      final selected = entries.any((entry) => entry.value == '$value')
          ? '$value'
          : null;
      return AssociationSearchableSelect<String>(
        key: ValueKey(
          '${identityHashCode(values)}:$key:${entries.length}:$selected',
        ),
        initialValue: selected,
        isExpanded: true,
        decoration: decoration,
        items: entries,
        validator: (value) => _validateRequired(required, value),
        onChanged: _busy || entries.isEmpty
            ? null
            : (value) {
                setState(() {
                  values[key] = value;
                  if (key == 'governorate_id') {
                    _values.remove('city_id');
                    _values.remove('area_id');
                    _locations.remove('city_id');
                    _locations.remove('area_id');
                  } else if (key == 'city_id') {
                    _values.remove('area_id');
                    _locations.remove('area_id');
                  }
                });
                if (value != null && key == 'governorate_id')
                  unawaited(_loadLocations('city_id', 'cities', value));
                if (value != null && key == 'city_id')
                  unawaited(_loadLocations('area_id', 'areas', value));
              },
      );
    }
    if (type == 'date') {
      return FormField<String>(
        initialValue: value == null ? null : '$value'.split('T').first,
        validator: (value) => _validateRequired(required, value),
        builder: (state) => InkWell(
          onTap: _busy
              ? null
              : () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate:
                        DateTime.tryParse(state.value ?? '') ?? DateTime.now(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked == null || !mounted) return;
                  final date = picked.toIso8601String().split('T').first;
                  values[key] = date;
                  state.didChange(date);
                },
          child: InputDecorator(
            decoration: decoration.copyWith(
              errorText: state.errorText,
              suffixIcon: const Icon(Icons.calendar_today_outlined),
            ),
            child: Text(state.value ?? '—'),
          ),
        ),
      );
    }
    return TextFormField(
      key: ValueKey('${identityHashCode(values)}:$key'),
      initialValue: value == null ? '' : '$value',
      decoration: decoration,
      readOnly:
          key == 'national_id' &&
          ['wheelchair', 'photographer'].contains(widget.form),
      enabled: !_busy,
      keyboardType: type == 'number'
          ? const TextInputType.numberWithOptions(decimal: true)
          : type == 'textarea'
          ? TextInputType.multiline
          : TextInputType.text,
      maxLines: type == 'textarea' ? 3 : 1,
      validator: (value) => _validateRequired(required, value),
      onChanged: (value) => values[key] = value,
    );
  }

  String _multipartKey(String key) {
    final parts = key.split('.');
    return parts.first + parts.skip(1).map((value) => '[$value]').join();
  }

  Future<void> _submit() async {
    if (_groups.any(
      (group) =>
          group['required'] == true && (_rows['${group['key']}'] ?? []).isEmpty,
    )) {
      await _alert(
        false,
        associationEnglishSelected(context)
            ? 'Add the required family details.'
            : 'أضف بيانات أفراد الأسرة المطلوبة.',
      );
      return;
    }
    if (!_form.currentState!.validate()) {
      await _alert(
        false,
        associationEnglishSelected(context)
            ? 'Complete the required fields.'
            : 'يرجى استكمال الحقول المطلوبة.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final data = <String, dynamic>{};
      if (_correctionRevision != null) {
        final key = '${_fields.single['key']}';
        data['correction_revision'] = _correctionRevision;
        data[key] = '${_values[key] ?? ''}';
      }
      Future<void> append(String key, dynamic value) async {
        if (value == null || value == '') return;
        data[_multipartKey(key)] = value is XFile
            ? await MultipartFile.fromFile(value.path, filename: value.name)
            : '$value';
      }

      for (final entry in _values.entries) {
        await append(entry.key, entry.value);
      }
      for (final group in _rows.entries) {
        for (var i = 0; i < group.value.length; i++) {
          for (final entry in group.value[i].entries) {
            await append('${group.key}.$i.${entry.key}', entry.value);
          }
        }
      }
      await widget.repository.session.associationRequest(
        'POST',
        'legacy-forms/${widget.form}/submit',
        data: FormData.fromMap(data),
        timeout: const Duration(minutes: 3),
      );
      if (!mounted || !widget.repository.current) return;
      await _alert(
        true,
        associationEnglishSelected(context)
            ? 'Your request was submitted for review.'
            : 'تم إرسال طلبك للمراجعة.',
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      final response = error is DioException ? error.response?.data : null;
      final messages = response is Map && response['errors'] is Map
          ? (response['errors'] as Map).values
                .expand((value) => value is List ? value : [value])
                .join('\n')
          : workspaceError(error);
      await _alert(false, messages);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: _loading
        ? const AppLoadingSkeleton(lines: 8)
        : _error != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!),
                TextButton(
                  onPressed: _load,
                  child: const AssociationText('إعادة المحاولة'),
                ),
              ],
            ),
          )
        : _readOnly
        ? ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.fact_check_outlined),
                  title: AssociationText(associationLegacyStatus(_status)),
                  subtitle: _reason?.isNotEmpty == true ? Text(_reason!) : null,
                ),
              ),
              for (final field in _fields)
                if (_submittedAnswers.containsKey(field['key']))
                  ListTile(
                    title: Text(_label(field)),
                    subtitle: Text(_submittedLabel(field)),
                  ),
            ],
          )
        : AbsorbPointer(
            absorbing: _busy,
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_status == 'correction_requested')
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.edit_note),
                        title: const AssociationText('يلزم تصحيح بعض الحقول'),
                        subtitle: _reason == null ? null : Text(_reason!),
                      ),
                    ),
                  if (_fields.any((field) => field['type'] != 'file'))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AssociationText(
                        'البيانات الأساسية',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  for (final field in _fields.where(
                    (field) => field['type'] != 'file',
                  ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _field(field, _values),
                    ),
                  if (_fields.any((field) => field['type'] == 'file')) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AssociationText(
                        'المرفقات',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    for (final field in _fields.where(
                      (field) => field['type'] == 'file',
                    ))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _field(field, _values),
                      ),
                  ],
                  for (final group in _groups) ...[
                    Text(
                      '${group['key'] == 'orphans' ? (associationEnglishSelected(context) ? 'Orphans' : 'الأيتام') : (associationEnglishSelected(context) ? 'Family members' : 'أفراد الأسرة')}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    for (final row
                        in _rows['${group['key']}'] ?? <Map<String, dynamic>>[])
                      Card(
                        key: ObjectKey(row),
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              for (final field in _maps(group['fields']))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _field(field, row),
                                ),
                              if (!_maps(group['fields']).any(
                                (field) => field['key'] == 'family_member_id',
                              ))
                                TextButton.icon(
                                  icon: const Icon(Icons.remove_circle_outline),
                                  label: const AssociationText('حذف'),
                                  onPressed: () => setState(
                                    () => _rows['${group['key']}']!.remove(row),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (!_maps(
                      group['fields'],
                    ).any((field) => field['key'] == 'family_member_id'))
                      OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => _rows['${group['key']}']!.add({})),
                        icon: const Icon(Icons.add),
                        label: const AssociationText('إضافة فرد'),
                      ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton.icon(
                    onPressed: _busy ? null : _submit,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                    label: AssociationText(
                      _status == 'correction_requested'
                          ? 'إعادة إرسال الطلب'
                          : 'إرسال الطلب',
                    ),
                  ),
                ],
              ),
            ),
          ),
  );
}
