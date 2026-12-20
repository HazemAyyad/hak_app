import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/localization/time_picker_12h.dart';
import '../data/association_repository.dart';
import 'admin_workspace_page.dart' show workspaceError, workspaceConfirm;
import 'association_form_designer.dart';
import 'association_submission_page.dart';
import 'association_notification_editor.dart';
import 'association_invitation_editor.dart';
import 'association_import_page.dart';
import 'association_record_action.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import '../../association/presentation/association_guard.dart';
import '../../association/presentation/association_attachment_page.dart';

String associationLabel(Map row) =>
    '${row['_label'] ?? row['full_name'] ?? row['title'] ?? row['name'] ?? row['subject'] ?? row['result'] ?? row['action'] ?? row['id'] ?? ''}';

class AssociationRecordsPage extends StatefulWidget {
  const AssociationRecordsPage({
    super.key,
    required this.repository,
    required this.module,
    required this.title,
    this.createOnOpen = false,
    this.filter = const {},
  });
  final AssociationRepository repository;
  final String module, title;
  final bool createOnOpen;
  final Map<String, dynamic> filter;
  @override
  State<AssociationRecordsPage> createState() => _AssociationRecordsPageState();
}

class _AssociationRecordsPageState extends State<AssociationRecordsPage> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true, _opened = false, _exporting = false, _trashed = false;
  int _page = 1, _generation = 0;
  String _query = '';
  Map<String, String> _beneficiaryFilters = {};
  Timer? _debounce;
  String get path => 'records/${widget.module}';
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = Uri(
        queryParameters: {
          'page': '$_page',
          'q': _query,
          if (_trashed) 'trashed': '1',
          ..._beneficiaryFilters,
          for (final item in widget.filter.entries) item.key: '${item.value}',
        },
      ).query;
      final data = await widget.repository.read('$path?$query');
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = data;
        _loading = false;
      });
      if (widget.createOnOpen && !_opened && data['can_create'] == true) {
        _opened = true;
        await _edit({});
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _edit(Map<String, dynamic> record) async {
    try {
      var metadata = _data!;
      if (record['id'] != null) {
        metadata = await widget.repository.read(
          '$path/${record['id']}${_trashed ? '?trashed=1' : ''}',
        );
        record = Map<String, dynamic>.from(metadata['record'] as Map);
      }
      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => AssociationGuard(
            session: widget.repository.session,
            account: widget.repository.store.account,
            admin: true,
            child: widget.module == 'forms'
                ? AssociationFormDesigner(
                    repository: widget.repository,
                    metadata: metadata,
                    record: record,
                  )
                : widget.module == 'notifications'
                ? AssociationNotificationEditor(
                    repository: widget.repository,
                    metadata: metadata,
                    record: record,
                  )
                : widget.module == 'submissions'
                ? AssociationSubmissionPage(
                    repository: widget.repository,
                    metadata: metadata,
                    record: record,
                  )
                : AssociationRecordEditor(
                    repository: widget.repository,
                    module: widget.module,
                    metadata: metadata,
                    record: record.isEmpty ? widget.filter : record,
                  ),
          ),
        ),
      );
      if (saved == true && mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _import() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AssociationGuard(
          session: widget.repository.session,
          account: widget.repository.store.account,
          admin: true,
          child: AssociationImportPage(
            repository: widget.repository,
            module: widget.module,
            metadata: _data!,
          ),
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _filterBeneficiaries() async {
    final filters = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BeneficiaryFiltersSheet(
        repository: widget.repository,
        filters: _beneficiaryFilters,
      ),
    );
    if (filters == null || !mounted) return;
    _beneficiaryFilters = filters;
    _page = 1;
    await _load();
  }

  Future<void> _changeMeatAvailability(bool open) async {
    if (!await workspaceConfirm(
      context,
      'تسجيلات الأضاحي',
      open ? 'فتح التسجيل للمستفيدين؟' : 'إغلاق التسجيل للمستفيدين؟',
    ))
      return;
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      await widget.repository.session.adminRequest(
        'PUT',
        'association/meat/availability',
        data: {'operation_id': operationId(), 'open': open},
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted)
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
    }
  }

  Future<void> _export() async {
    final format = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const AssociationText('تصدير النتائج الحالية'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'xlsx'),
            child: const Text('Excel (.xlsx)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'csv'),
            child: const Text('CSV (.csv)'),
          ),
        ],
      ),
    );
    if (format == null || !mounted) return;
    setState(() {
      _exporting = true;
      _error = null;
    });
    File? file;
    try {
      final directory = await getTemporaryDirectory();
      final folder = Directory(
        '${directory.path}/haq_exports/${widget.repository.store.account}',
      );
      await folder.create(recursive: true);
      file = File(
        '${folder.path}/${DateTime.now().microsecondsSinceEpoch}.$format',
      );
      final metadata = await widget.repository.session
          .downloadAssociationExport(
            widget.module,
            file.path,
            filter: {
              'q': _query,
              ..._beneficiaryFilters,
              for (final entry in widget.filter.entries)
                entry.key: '${entry.value}',
              'format': format,
            },
          );
      if (!mounted || !widget.repository.current) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType: format == 'xlsx'
                  ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
                  : 'text/csv',
            ),
          ],
          fileNameOverrides: ['${metadata['name']}'],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (file != null && await file.exists()) await file.delete();
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        if ((_data?['actions'] as List? ?? []).contains('restore'))
          IconButton(
            onPressed: _loading || _exporting
                ? null
                : () {
                    _trashed = !_trashed;
                    _page = 1;
                    unawaited(_load());
                  },
            tooltip: _trashed ? 'السجلات النشطة' : 'السجلات المحذوفة',
            icon: Icon(_trashed ? Icons.people_outline : Icons.delete_outline),
          ),
        if (_data?['can_import'] == true)
          IconButton(
            onPressed: _loading || _exporting ? null : _import,
            tooltip: 'استيراد كشف',
            icon: const Icon(Icons.file_upload_outlined),
          ),
        if (_data?['can_export'] == true)
          IconButton(
            onPressed: _loading || _exporting ? null : _export,
            tooltip: 'تصدير النتائج الحالية',
            icon: const Icon(Icons.file_download_outlined),
          ),
        IconButton(
          onPressed: _loading ? null : _load,
          tooltip: 'تحديث',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: _data?['can_create'] == true
        ? FloatingActionButton.extended(
            onPressed: () => _edit({}),
            icon: const Icon(Icons.add),
            label: const AssociationText('إضافة'),
          )
        : null,
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          TextField(
            decoration: const InputDecoration(
              label: AssociationText("البحث بالاسم أو الهوية أو الهاتف"),
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _query = value;
              _page = 1;
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _load);
            },
          ),
          const SizedBox(height: 12),
          if (widget.module == 'meat' && _data?['registration_open'] is bool)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('فتح تسجيلات الأضاحي'),
              value: _data!['registration_open'] as bool,
              onChanged: _data?['can_edit'] == true && !_loading
                  ? _changeMeatAvailability
                  : null,
            ),
          if (widget.module == 'beneficiaries')
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : _filterBeneficiaries,
                icon: const Icon(Icons.tune),
                label: AssociationText(
                  _beneficiaryFilters.isEmpty
                      ? 'البحث المتقدم'
                      : 'تعديل فلاتر البحث',
                ),
              ),
            ),
          if (_trashed)
            const AssociationText('السجلات المحذوفة — الاستعادة حسب الصلاحية'),
          if (_data?['_cached_at'] != null)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: AssociationText(
                  'نسخة محفوظة دون اتصال. قد تتغير البيانات عند المزامنة.',
                ),
              ),
            ),
          if (_loading || _exporting)
            const Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_data != null) Text('عدد النتائج: ${_data!['total'] ?? 0}'),
          if (!_loading && (_data?['items'] as List? ?? []).isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: AssociationText('لا توجد سجلات مطابقة.'),
            ),
          for (final raw in _data?['items'] as List? ?? [])
            Builder(
              builder: (context) {
                final row = Map<String, dynamic>.from(raw as Map);
                final details = [
                  row['national_id'],
                  row['access_code'],
                  if (widget.module == 'submissions' &&
                      !associationEnglishSelected(context))
                    const {
                          'submitted': 'قيد المراجعة',
                          'approved': 'مقبول',
                          'rejected': 'مرفوض',
                          'correction_requested': 'بانتظار التصحيح',
                          'archived': 'مؤرشف',
                        }[row['status']] ??
                        row['status']
                  else
                    row['status'],
                  row['event_date'],
                  row['created_at'],
                ].where((value) => value != null).join(' · ');
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    title: Text(associationLabel(row)),
                    subtitle: details.isEmpty ? null : Text(details),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => _edit(row),
                  ),
                );
              },
            ),
          if (_data != null)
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
                Text('صفحة $_page'),
                TextButton(
                  onPressed: _data!['has_more'] == true && !_loading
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

class _BeneficiaryFiltersSheet extends StatefulWidget {
  const _BeneficiaryFiltersSheet({
    required this.repository,
    required this.filters,
  });

  final AssociationRepository repository;
  final Map<String, String> filters;

  @override
  State<_BeneficiaryFiltersSheet> createState() =>
      _BeneficiaryFiltersSheetState();
}

class _BeneficiaryFiltersSheetState extends State<_BeneficiaryFiltersSheet> {
  final _form = GlobalKey<FormState>();
  late final Map<String, String> _values = Map.of(widget.filters);
  String? _categoryLabel;

  void _set(String key, String? value) {
    if (value == null || value.trim().isEmpty) {
      _values.remove(key);
    } else {
      _values[key] = value.trim();
    }
  }

  Future<void> _chooseCategory() async {
    final selected = int.tryParse(_values['category_id'] ?? '');
    final rows = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: 'categories',
        forModule: 'beneficiaries',
        multiple: false,
        selected: selected == null ? [] : [selected],
      ),
    );
    if (!mounted || rows == null || rows.isEmpty) return;
    setState(() {
      _values['category_id'] = '${rows.first['id']}';
      _categoryLabel = '${rows.first['label']}';
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AssociationText(
                'البحث المتقدم',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: _values['location'],
                maxLength: 120,
                decoration: const InputDecoration(
                  label: AssociationText('المدينة أو العنوان'),
                ),
                onChanged: (value) => _set('location', value),
              ),
              AssociationSearchableSelect<String>(
                initialValue: _values['target_case'] ?? '',
                isExpanded: true,
                decoration: const InputDecoration(
                  label: AssociationText('نوع الحالة'),
                ),
                items: [
                  for (final value in [
                    '',
                    'الأيتام',
                    'حالات البتر',
                    'الحالات المرضية',
                    'مساكن الجرحى والمرضى',
                    'فئات أخرى',
                  ])
                    DropdownMenuItem(
                      value: value,
                      child: AssociationText(value.isEmpty ? 'الكل' : value),
                    ),
                ],
                onChanged: (value) => _set('target_case', value),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const AssociationText('الفئة'),
                subtitle: Text(
                  _categoryLabel ?? _values['category_id'] ?? 'الكل',
                ),
                onTap: _chooseCategory,
                trailing: _values.containsKey('category_id')
                    ? IconButton(
                        onPressed: () => setState(() {
                          _values.remove('category_id');
                          _categoryLabel = null;
                        }),
                        icon: const Icon(Icons.clear),
                      )
                    : const Icon(Icons.chevron_right),
              ),
              for (final entry in const {
                'benefit_from': 'عدد الاستفادة من',
                'benefit_to': 'عدد الاستفادة إلى',
              }.entries)
                TextFormField(
                  initialValue: _values[entry.key],
                  decoration: InputDecoration(
                    label: AssociationText(entry.value),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (value) => _set(entry.key, value),
                  validator: (value) {
                    if (value == null || value.isEmpty) return null;
                    final number = int.tryParse(value);
                    if (number == null) return 'أدخل عددًا صحيحًا';
                    final minimum = int.tryParse(_values['benefit_from'] ?? '');
                    if (entry.key == 'benefit_to' &&
                        minimum != null &&
                        number < minimum) {
                      return 'الحد الأعلى أقل من الحد الأدنى';
                    }
                    return null;
                  },
                ),
              AssociationSearchableSelect<String>(
                initialValue: _values['sort'] ?? '',
                decoration: const InputDecoration(
                  label: AssociationText('ترتيب النتائج'),
                ),
                items: [
                  for (final entry in const {
                    '': 'الأحدث',
                    'benefit_asc': 'الأقل استفادة',
                    'benefit_desc': 'الأكثر استفادة',
                    'name_asc': 'الاسم تصاعديًا',
                    'name_desc': 'الاسم تنازليًا',
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: AssociationText(entry.value),
                    ),
                ],
                onChanged: (value) => _set('sort', value),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  if (_form.currentState!.validate()) {
                    Navigator.pop(context, _values);
                  }
                },
                child: const AssociationText('تطبيق الفلاتر'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, <String, String>{}),
                child: const AssociationText('مسح الفلاتر'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class AssociationRecordEditor extends StatefulWidget {
  const AssociationRecordEditor({
    super.key,
    required this.repository,
    required this.module,
    required this.metadata,
    required this.record,
  });
  final AssociationRepository repository;
  final String module;
  final Map<String, dynamic> metadata, record;
  @override
  State<AssociationRecordEditor> createState() =>
      _AssociationRecordEditorState();
}

class _AssociationRecordEditorState extends State<AssociationRecordEditor> {
  final _form = GlobalKey<FormState>();
  final _values = <String, dynamic>{};
  final _controllers = <String, TextEditingController>{};
  final _changed = <String>{};
  final _pendingFiles = <String, String>{};
  final _lookupLabels = <String, String>{};
  final _uploading = <String>{};
  String? _error;
  bool _busy = false, _saved = false;
  int? get id => (widget.record['id'] as num?)?.toInt();
  bool get editable => id == null
      ? widget.metadata['can_create'] == true
      : widget.metadata['can_edit'] == true;
  List<Map<String, dynamic>> get fields => [
    for (final raw in widget.metadata['fields'] as List? ?? [])
      Map<String, dynamic>.from(raw as Map),
  ];
  @override
  void initState() {
    super.initState();
    for (final field in fields) {
      final key = field['key'] as String;
      var value = widget.record[key];
      if (id == null &&
          !widget.record.containsKey(key) &&
          field['default'] != null) {
        value = field['default'];
        if (field['type'] == 'bool') {
          value = value == true || value == 1 || value == '1';
        }
        _changed.add(key);
      }
      _values[key] = value;
      if (['text', 'textarea', 'number', 'password'].contains(field['type'])) {
        _controllers[key] = TextEditingController(
          text: value == null ? '' : '$value',
        );
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _set(String key, dynamic value) => setState(() {
    _values[key] = value;
    _changed.add(key);
  });

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_pendingFiles.isNotEmpty || _uploading.isNotEmpty) {
      setState(() => _error = 'انتظر اكتمال المرفقات ثم احفظ.');
      return;
    }
    final record = <String, dynamic>{};
    for (final field in fields.where((field) => field['readonly'] != true)) {
      final key = field['key'] as String;
      if (id != null && !_changed.contains(key)) continue;
      dynamic value = _controllers[key]?.text ?? _values[key];
      if (value is String && value.isEmpty) value = null;
      if (field['type'] == 'number' && value != null) {
        value = num.tryParse('$value');
      }
      if (value == null && id == null) continue;
      record[key] = value;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.submit(
        id == null ? 'POST' : 'PUT',
        'records/${widget.module}${id == null ? '' : '/$id'}',
        {
          'record': record,
          if (id != null) 'expected_revision': widget.record['_revision'],
        },
      );
      if (!mounted) return;
      _saved = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['queued'] == true
                ? 'حُفظت العملية للمزامنة عند عودة الاتصال.'
                : 'تم حفظ التغييرات.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _file(Map<String, dynamic> field) async {
    final key = field['key'] as String;
    final file = await openFile();
    if (file == null || !mounted) return;
    setState(() {
      _uploading.add(key);
      _error = null;
    });
    try {
      final state = await widget.repository.upload(
        file,
        widget.module,
        key,
        recordId: id,
      );
      if (!mounted) return;
      if (state['status'] == 'complete') {
        _set(key, (state['upload'] as Map)['url']);
      } else {
        setState(() => _pendingFiles[key] = state['id'] as String);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${workspaceError(error)} يمكنك اختيار الملف نفسه لاستكمال الأجزاء المحفوظة.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading.remove(key));
    }
  }

  Future<void> _checkFile(String key) async {
    try {
      final state = await widget.repository.read(
        'transfers/${_pendingFiles[key]}',
        cache: false,
      );
      if (!mounted) return;
      if (state['status'] == 'complete') {
        setState(() => _pendingFiles.remove(key));
        _set(key, (state['upload'] as Map)['url']);
      } else if (state['status'] == 'failed') {
        setState(
          () =>
              _error = 'تعذّرت معالجة المرفق. اختر الملف نفسه لإعادة المحاولة.',
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: AssociationText('ما زال المرفق قيد المعالجة.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _lookup(Map<String, dynamic> field) async {
    final multiple = field['type'] == 'lookup_many';
    final value = _values[field['key']];
    final picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: field['lookup'] as String,
        forModule: widget.module,
        multiple: multiple,
        selected: value is List
            ? List<int>.from(value)
            : value is num
            ? [value.toInt()]
            : [],
      ),
    );
    if (picked == null || !mounted) return;
    for (final row in picked) {
      _lookupLabels['${field['key']}:${row['id']}'] = '${row['label']}';
    }
    _set(
      field['key'] as String,
      multiple
          ? [for (final row in picked) row['id']]
          : picked.firstOrNull?['id'],
    );
  }

  Future<void> _date(Map<String, dynamic> field) async {
    final key = field['key'] as String;
    final type = field['type'];
    final old =
        DateTime.tryParse('${_values[key]}')?.toLocal() ?? DateTime.now();
    DateTime? date = old;
    if (type != 'time') {
      date = await showDatePicker(
        context: context,
        initialDate: old,
        firstDate: DateTime(1900),
        lastDate: DateTime(2100),
      );
      if (date == null || !mounted) return;
    }
    TimeOfDay? time;
    if (type != 'date') {
      final parts = '${_values[key]}'.split(':');
      time = await showTimePicker12h(
        context: context,
        initialTime: type == 'time' && parts.length >= 2
            ? TimeOfDay(
                hour: int.tryParse(parts[0]) ?? 0,
                minute: int.tryParse(parts[1]) ?? 0,
              )
            : TimeOfDay.fromDateTime(old),
      );
      if (time == null || !mounted) return;
    }
    String two(int value) => '$value'.padLeft(2, '0');
    _set(
      key,
      type == 'time'
          ? '${two(time!.hour)}:${two(time.minute)}:00'
          : type == 'date'
          ? '${date.year}-${two(date.month)}-${two(date.day)}'
          : DateTime(
              date.year,
              date.month,
              date.day,
              time!.hour,
              time.minute,
            ).toUtc().toIso8601String(),
    );
  }

  Widget _field(Map<String, dynamic> field) {
    final key = field['key'] as String;
    final label =
        '${associationFieldLabel(context, field)}${field['required'] == true ? ' *' : ''}';
    final value = _values[key];
    final enabled = editable && !_busy && field['readonly'] != true;
    switch (field['type']) {
      case 'bool':
        return SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: value == true || value == 1,
          onChanged: enabled ? (value) => _set(key, value) : null,
        );
      case 'lookup':
      case 'lookup_many':
        final values = value is List
            ? value
            : value == null
            ? []
            : [value];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(
            values
                .map((item) => _lookupLabels['$key:$item'] ?? 'رقم $item')
                .join('، '),
          ),
          trailing: const Icon(Icons.search),
          onTap: enabled ? () => _lookup(field) : null,
        );
      case 'date':
      case 'datetime':
      case 'time':
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(value == null ? 'اختيار' : '$value'),
          trailing: const Icon(Icons.calendar_month_outlined),
          onTap: enabled ? () => _date(field) : null,
        );
      case 'file':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            for (final attachment
                in ((widget.record['_attachments'] as Map?)?[key] as List? ??
                    []))
              if (associationAttachmentId(attachment['url']) == null)
                TextButton.icon(
                  onPressed: () => openAssociationAttachmentResource(
                    context,
                    widget.repository.session,
                    '${attachment['path']}',
                  ),
                  icon: const Icon(Icons.attach_file),
                  label: Text('${attachment['name']}'),
                ),
            if (value != null && associationAttachmentId(value) != null)
              TextButton.icon(
                onPressed: () => openAssociationAttachment(
                  context,
                  widget.repository.session,
                  '$value',
                  administration: true,
                ),
                icon: const Icon(Icons.attach_file),
                label: const AssociationText('عرض المرفق المحفوظ'),
              ),
            if (_uploading.contains(key))
              const Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            if (_pendingFiles.containsKey(key))
              TextButton.icon(
                onPressed: () => _checkFile(key),
                icon: const Icon(Icons.refresh),
                label: const AssociationText('قيد المعالجة — تحقق من المرفق'),
              ),
            if (enabled)
              OutlinedButton.icon(
                onPressed: _uploading.contains(key) ? null : () => _file(field),
                icon: const Icon(Icons.attach_file),
                label: const AssociationText('اختيار مرفق'),
              ),
          ],
        );
      case 'select':
        final options = [
          for (final raw in field['options'] as List? ?? [])
            raw is Map
                ? Map<String, dynamic>.from(raw)
                : {'value': raw, 'label': '$raw'},
        ];
        return AssociationSearchableSelect<dynamic>(
          initialValue: options.any((option) => option['value'] == value)
              ? value
              : null,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          isExpanded: true,
          items: [
            for (final option in options)
              DropdownMenuItem(
                value: option['value'],
                child: Text('${option['label']}'),
              ),
          ],
          onChanged: enabled ? (value) => _set(key, value) : null,
        );
      case 'multiselect':
        final selected = value is List ? value : [];
        return ExpansionTile(
          title: Text(label),
          subtitle: Text('${selected.length} اختيار'),
          children: [
            AssociationSearchableChecklist(
              options: List<dynamic>.from(field['options'] as List? ?? []),
              selected: List<dynamic>.from(selected),
              onChanged: enabled ? (selection) => _set(key, selection) : null,
            ),
          ],
        );
      case 'json':
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(
            value == null
                ? 'لا توجد بيانات إضافية'
                : value is List
                ? '${value.length} عنصر'
                : 'بيانات محفوظة',
          ),
        );
      default:
        return TextFormField(
          controller: _controllers[key],
          enabled: enabled,
          obscureText: field['type'] == 'password',
          minLines: field['type'] == 'textarea' ? 3 : 1,
          maxLines: field['type'] == 'textarea' ? 8 : 1,
          keyboardType: field['type'] == 'number'
              ? const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                )
              : TextInputType.text,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          validator: (value) =>
              enabled &&
                  field['required'] == true &&
                  (value?.trim().isEmpty ?? true)
              ? 'هذا الحقل مطلوب'
              : field['type'] == 'number' &&
                    value != null &&
                    value.isNotEmpty &&
                    num.tryParse(value) == null
              ? 'أدخل رقمًا صحيحًا'
              : null,
          onChanged: (_) => setState(() => _changed.add(key)),
        );
    }
  }

  bool _actionApplied(String action) => switch (action) {
    'request_correction' ||
    'review' => widget.record['_correction_pending'] == true,
    'invite' =>
      widget.record['is_sent_for_attendance'] == true ||
          widget.record['is_sent_for_attendance'] == 1,
    'attend' =>
      widget.record['is_attended'] == true || widget.record['is_attended'] == 1,
    'benefit' =>
      widget.record['is_benefited'] == true ||
          widget.record['is_benefited'] == 1,
    'confirm' =>
      widget.module == 'embassy'
          ? widget.record['attended'] == true || widget.record['attended'] == 1
          : widget.module == 'meat'
          ? (widget.record['receipt'] as Map? ?? {}).isNotEmpty
          : widget.record['todays_distribution'] != null,
    'restore' => widget.record['_deleted'] != true,
    _ => false,
  };

  Future<void> _action(String action) async {
    if (_changed.isNotEmpty &&
        !await workspaceConfirm(
          context,
          'تعديلات غير محفوظة',
          'سيُنفذ الإجراء على السجل المحفوظ. مغادرة التعديلات الحالية والمتابعة؟',
        )) {
      return;
    }
    if (!mounted) return;
    final fields = [
      for (final raw
          in (widget.metadata['action_forms'] as Map?)?[action] as List? ?? [])
        Map<String, dynamic>.from(raw as Map),
    ];
    final data = await showAssociationRecordAction(
      context,
      action: action,
      fields: fields,
      record: widget.record,
      explanation: action == 'purge'
          ? associationText(
              context,
              'سيُحذف ملف المستفيد وحسابه المرتبط نهائيًا. لا يمكن التراجع.',
            )
          : action == 'delete'
          ? 'سيُحذف السجل من القوائم النشطة مع حفظ أثر العملية.'
          : action == 'confirm' && widget.module == 'ramadan-beneficiaries'
          ? 'تسجيل استلام وجبات اليوم حسب العدد المخصص حاليًا للمستفيد.'
          : 'تنفيذ الإجراء على ${associationLabel(widget.record)}؟',
    );
    if (data == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final path = 'records/${widget.module}/$id/action';
      final payload = {
        'action': action,
        'expected_revision': widget.record['_revision'],
        ...data,
        if (action == 'reactivate')
          'ends_at': DateTime.now()
              .add(const Duration(hours: 24))
              .toUtc()
              .toIso8601String(),
      };
      final result = action == 'purge'
          ? await widget.repository.session.adminRequest(
              'POST',
              'association/$path',
              data: {...payload, 'operation_id': operationId()},
            )
          : await widget.repository.submit('POST', path, payload);
      if (mounted) {
        _saved = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['queued'] == true
                  ? 'حُفظت العملية للمزامنة.'
                  : result['already_applied'] == true
                  ? 'الإجراء مسجّل سابقًا.'
                  : 'تم تنفيذ الإجراء.',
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

  Future<void> _profileFields() async {
    final fields = [
      for (final raw in widget.record['_profile_fields'] as List? ?? [])
        Map<String, dynamic>.from(raw as Map),
    ];
    final selected = List<String>.from(
      (widget.record['_profile_settings'] as Map?)?['editable_fields']
              as List? ??
          [],
    ).toSet();
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const AssociationText('فتح حقول لتصحيح المستفيد'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AssociationText(
                    'العنوان وأرقام التواصل متاحة مباشرة. الحقول التي تختارها هنا متاحة للتصحيح مرة واحدة بعد الحفظ.',
                  ),
                  for (final field in fields)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(associationFieldLabel(context, field)),
                      value: selected.contains(field['key']),
                      onChanged: (value) => update(() {
                        value == true
                            ? selected.add(field['key'] as String)
                            : selected.remove(field['key']);
                      }),
                    ),
                  TextField(
                    controller: reason,
                    decoration: const InputDecoration(
                      label: AssociationText("سبب فتح الحقول أو إيقافها *"),
                    ),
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
              onPressed: () {
                if (reason.text.trim().length >= 3) Navigator.pop(ctx, true);
              },
              child: const AssociationText('حفظ التفويض'),
            ),
          ],
        ),
      ),
    );
    final explanation = reason.text;
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.submit(
        'POST',
        'beneficiaries/$id/profile-fields',
        {'fields': selected.toList(), 'reason': explanation},
      );
      if (mounted) {
        _saved = true;
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issueCategoryCode() async {
    final rows = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: 'categories',
        forModule: 'beneficiaries',
        multiple: false,
        selected: const [],
      ),
    );
    if (!mounted || rows == null || rows.isEmpty) return;
    await _issueCode('category-code', {'category_id': rows.first['id']});
  }

  Future<void> _issueEnrollmentCode() async {
    if (!await workspaceConfirm(
      context,
      'إصدار كود التسجيل',
      'تحقق من هوية المستفيد وهاتفه قبل إصدار كود التسجيل الأول.',
    ))
      return;
    if (mounted) await _issueCode('enrollment-code', {});
  }

  Future<void> _issueCode(String endpoint, Map<String, dynamic> data) async {
    setState(() => _busy = true);
    try {
      final result = await widget.repository.session.adminRequest(
        'POST',
        'association/beneficiaries/$id/$endpoint',
        data: data,
      );
      if (!mounted || !widget.repository.current) return;
      final code = '${result['code']}';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            associationEnglishSelected(context) ? 'Access code' : 'كود التفعيل',
          ),
          content: SelectableText('$code\n${result['expires_at']}'),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(associationEnglishSelected(context) ? 'Copy' : 'نسخ'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const AssociationText('إغلاق'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewFamilyRequests() async {
    setState(() => _busy = true);
    try {
      final data = await widget.repository.session.adminRequest(
        'GET',
        'association/beneficiaries/$id/family-requests',
      );
      if (!mounted || !widget.repository.current) return;
      final requests = data['items'] as List? ?? [];
      final selection = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            associationEnglishSelected(context)
                ? 'Family member requests'
                : 'طلبات إضافة أفراد الأسرة',
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (requests.isEmpty)
                    Text(
                      associationEnglishSelected(context)
                          ? 'No requests'
                          : 'لا توجد طلبات',
                    ),
                  for (final request in requests)
                    ListTile(
                      title: Text('${request['record']['full_name']}'),
                      subtitle: Text(
                        '${request['record']['national_id']} · ${request['record']['relation']} · ${request['status']}',
                      ),
                      onTap:
                          request['status'] == 'pending' &&
                              data['can_review'] == true
                          ? () => Navigator.pop(
                              ctx,
                              Map<String, dynamic>.from(request as Map),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const AssociationText('إغلاق'),
            ),
          ],
        ),
      );
      if (selection == null || !mounted) return;
      final reason = TextEditingController();
      final decision = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${selection['record']['full_name']}'),
          content: TextField(
            controller: reason,
            decoration: InputDecoration(
              labelText: associationEnglishSelected(context)
                  ? 'Review reason'
                  : 'سبب القرار',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const AssociationText('إلغاء'),
            ),
            OutlinedButton(
              onPressed: () {
                if (reason.text.trim().length >= 3)
                  Navigator.pop(ctx, 'rejected');
              },
              child: Text(
                associationEnglishSelected(context) ? 'Reject' : 'رفض',
              ),
            ),
            FilledButton(
              onPressed: () {
                if (reason.text.trim().length >= 3)
                  Navigator.pop(ctx, 'approved');
              },
              child: Text(
                associationEnglishSelected(context) ? 'Approve' : 'اعتماد',
              ),
            ),
          ],
        ),
      );
      final explanation = reason.text.trim();
      reason.dispose();
      if (decision == null || !mounted) return;
      final result = await widget.repository.submit(
        'POST',
        'beneficiaries/$id/family-requests/${selection['id']}',
        {'decision': decision, 'reason': explanation},
      );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['queued'] == true
                  ? associationText(context, 'حُفظت العملية للمزامنة.')
                  : associationText(context, 'تم تنفيذ الإجراء.'),
            ),
          ),
        );
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdrawInvitation() async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const AssociationText('سحب الدعوة يدويًا'),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            label: AssociationText("سبب سحب الدعوة *"),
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
            child: const AssociationText('سحب الدعوة'),
          ),
        ],
      ),
    );
    final explanation = reason.text;
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.submit('POST', 'invitations/$id/withdraw', {
        'reason': explanation,
        'expected_revision': widget.record['_invitation_revision'],
      });
      if (mounted) {
        _saved = true;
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
    canPop: _saved || _changed.isEmpty && _uploading.isEmpty,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || _busy) return;
      if (await workspaceConfirm(
            context,
            'مغادرة التعديل',
            'توجد تغييرات لم تُحفظ. مغادرة الصفحة؟',
          ) &&
          context.mounted) {
        setState(() => _saved = true);
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          id == null
              ? 'إضافة ${widget.metadata['title'] ?? ''}'
              : associationLabel(widget.record),
        ),
      ),
      bottomNavigationBar: editable
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ التغييرات'),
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
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (widget.record['_previous_wheelchair_benefit']
                case final bool benefited)
              ListTile(
                leading: Icon(benefited ? Icons.history : Icons.info_outline),
                title: AssociationText(
                  benefited
                      ? 'مسجّل في كشف الكراسي السابق'
                      : 'لا يوجد سجل في كشف الكراسي السابق',
                ),
              ),
            for (final field in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _field(field),
              ),
            for (final relation in widget.record['_relations'] as List? ?? [])
              if (widget.repository.session.can(
                'association.${relation['module']}.view',
              ))
                Card(
                  child: ListTile(
                    title: Text('${relation['title']}'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AssociationGuard(
                          session: widget.repository.session,
                          account: widget.repository.store.account,
                          admin: true,
                          child: AssociationRecordsPage(
                            repository: widget.repository,
                            module: '${relation['module']}',
                            title: '${relation['title']}',
                            filter: Map<String, dynamic>.from(
                              relation['filter'] as Map,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            if (fields.isEmpty)
              for (final value in widget.record.entries.where(
                (item) => !item.key.startsWith('_'),
              ))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('${value.key}: ${value.value}'),
                ),
            if (widget.record['_correction_pending'] == true)
              const ListTile(
                leading: Icon(Icons.edit_note),
                title: AssociationText('بانتظار تصحيح المستفيد'),
              ),
            if (id != null)
              Wrap(
                spacing: 8,
                children: [
                  for (final action in [
                    'review',
                    'request_correction',
                    'reactivate',
                    'complete',
                    if (widget.module.startsWith('cases-')) ...[
                      'invite',
                      'attend',
                      'benefit',
                    ],
                    if ([
                      'embassy',
                      'meat',
                      'ramadan-beneficiaries',
                    ].contains(widget.module))
                      'confirm',
                    'delete',
                    'restore',
                    if (widget.record['_deleted'] == true) 'purge',
                    if (widget.module == 'beneficiaries' &&
                        [true, 1].contains(widget.record['is_blocked']) &&
                        widget.record['_deleted'] != true)
                      'unblock',
                  ])
                    if ((widget.metadata['actions'] as List? ?? []).contains(
                      action,
                    ))
                      OutlinedButton(
                        onPressed: _busy || _actionApplied(action)
                            ? null
                            : () => _action(action),
                        child: Text(
                          associationText(
                            context,
                            associationActionLabels[action]!,
                          ),
                        ),
                      ),
                ],
              ),
            if (id != null && widget.module == 'beneficiaries' && editable)
              OutlinedButton.icon(
                onPressed: _busy ? null : _profileFields,
                icon: const Icon(Icons.edit_note),
                label: const AssociationText(
                  'السماح للمستفيد بتصحيح حقول محددة',
                ),
              ),
            if (id != null && widget.module == 'beneficiaries' && editable)
              OutlinedButton.icon(
                onPressed: _busy ? null : _issueCategoryCode,
                icon: const Icon(Icons.vpn_key_outlined),
                label: Text(
                  associationEnglishSelected(context)
                      ? 'Issue category access code'
                      : 'إصدار كود انضمام لفئة',
                ),
              ),
            if (id != null && widget.module == 'beneficiaries' && editable)
              OutlinedButton.icon(
                onPressed: _busy ? null : _issueEnrollmentCode,
                icon: const Icon(Icons.person_add_alt),
                label: Text(
                  associationEnglishSelected(context)
                      ? 'Issue first-time enrollment code'
                      : 'إصدار كود التسجيل لأول مرة',
                ),
              ),
            if (id != null &&
                widget.module == 'beneficiaries' &&
                widget.repository.session.can(
                  'association.family-members.view',
                ))
              OutlinedButton.icon(
                onPressed: _busy ? null : _reviewFamilyRequests,
                icon: const Icon(Icons.groups_outlined),
                label: Text(
                  associationEnglishSelected(context)
                      ? 'Review family member requests'
                      : 'مراجعة طلبات أفراد الأسرة',
                ),
              ),
            if (widget.record['_profile_photo'] is String)
              TextButton.icon(
                onPressed: () => openAssociationAttachment(
                  context,
                  widget.repository.session,
                  widget.record['_profile_photo'] as String,
                  administration: true,
                ),
                icon: const Icon(Icons.portrait_outlined),
                label: const AssociationText('الصورة الشخصية في التطبيق'),
              ),
            if (id != null &&
                widget.module == 'events' &&
                (widget.metadata['actions'] as List? ?? []).contains('invite'))
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => AssociationGuard(
                            session: widget.repository.session,
                            account: widget.repository.store.account,
                            admin: true,
                            child: AssociationInvitationEditor(
                              repository: widget.repository,
                              event: widget.record,
                            ),
                          ),
                        ),
                      ),
                icon: const Icon(Icons.mark_email_unread_outlined),
                label: const AssociationText('استهداف الدعوات ومعاينتها'),
              ),
            if (id != null && widget.module == 'invitations' && editable)
              OutlinedButton(
                onPressed: _busy ? null : _withdrawInvitation,
                child: const AssociationText('سحب الدعوة يدويًا'),
              ),
          ],
        ),
      ),
    ),
  );
}

class AssociationLookupSheet extends StatefulWidget {
  const AssociationLookupSheet({
    super.key,
    required this.repository,
    required this.module,
    required this.forModule,
    required this.multiple,
    required this.selected,
  });
  final AssociationRepository repository;
  final String module, forModule;
  final bool multiple;
  final List<int> selected;
  @override
  State<AssociationLookupSheet> createState() => _AssociationLookupSheetState();
}

class _AssociationLookupSheetState extends State<AssociationLookupSheet> {
  final _selected = <int, Map<String, dynamic>>{};
  List<Map<String, dynamic>> _rows = [];
  String _query = '';
  String? _error;
  Timer? _timer;
  int _page = 1, _generation = 0;
  bool _more = false, _loading = true;
  @override
  void initState() {
    super.initState();
    for (final id in widget.selected) {
      _selected[id] = {'id': id, 'label': 'رقم $id'};
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = Uri(
        queryParameters: {
          'for_module': widget.forModule,
          'q': _query,
          'page': '$_page',
        },
      ).query;
      final data = await widget.repository.read(
        'lookup/${widget.module}?$query',
      );
      if (mounted && generation == _generation) {
        setState(() {
          _rows = [
            for (final row in data['items'] as List)
              Map<String, dynamic>.from(row as Map),
          ];
          _more = data['has_more'] == true;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .82,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                label: AssociationText("البحث والاختيار"),
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) {
                _query = value;
                _page = 1;
                _timer?.cancel();
                _timer = Timer(const Duration(milliseconds: 400), _load);
              },
            ),
          ),
          if (_loading)
            const Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          if (_error != null) Text(_error!),
          Expanded(
            child: ListView(
              children: [
                for (final row in _rows)
                  CheckboxListTile(
                    title: Text('${row['label']}'),
                    value: _selected.containsKey(row['id']),
                    onChanged: (checked) {
                      if (!widget.multiple) {
                        Navigator.pop(context, [row]);
                        return;
                      }
                      setState(() {
                        checked == true
                            ? _selected[row['id'] as int] = row
                            : _selected.remove(row['id']);
                      });
                    },
                  ),
              ],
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
              if (widget.multiple)
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, _selected.values.toList()),
                  child: Text('اختيار (${_selected.length})'),
                ),
              TextButton(
                onPressed: _more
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
