import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../data/association_repository.dart';
import 'admin_workspace_page.dart' show workspaceError, workspaceConfirm;
import 'association_records_page.dart' show AssociationLookupSheet;

class AssociationImportPage extends StatefulWidget {
  const AssociationImportPage({
    super.key,
    required this.repository,
    required this.module,
    required this.metadata,
  });
  final AssociationRepository repository;
  final String module;
  final Map<String, dynamic> metadata;
  @override
  State<AssociationImportPage> createState() => _AssociationImportPageState();
}

class _AssociationImportPageState extends State<AssociationImportPage> {
  XFile? _file;
  Map<String, dynamic>? _preview;
  String _mode = 'create';
  String? _identityUpload;
  List<Map<String, dynamic>> _categories = [];
  Map<String, dynamic>? _event;
  String _reason = '';
  bool get _deliveries => widget.module == 'deliveries';
  bool get _checking => _mode == 'check';
  bool _busy = false;
  String? _error, _progress;

  Future<void> _pickFile() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'CSV / Excel', extensions: ['csv', 'xlsx', 'xls']),
        ],
      );
      if (file != null && mounted) {
        setState(() {
          _file = file;
          _preview = null;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _pickCategories() async {
    final rows = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: 'categories',
        forModule: widget.module,
        multiple: true,
        selected: [for (final row in _categories) row['id'] as int],
      ),
    );
    if (rows != null && mounted) {
      setState(() {
        _categories = rows;
        _preview = null;
      });
    }
  }

  Future<void> _inspect() async {
    setState(() {
      _busy = true;
      _error = null;
      _preview = null;
      _progress = 'جارٍ رفع الكشف…';
    });
    try {
      var transfer = await widget.repository.upload(
        _file!,
        widget.module,
        '_import',
        onProgress: (done, total) {
          if (mounted) {
            setState(
              () => _progress =
                  'رفع الكشف: ${total > 0 ? (done * 100 / total).floor() : 0}%',
            );
          }
        },
      );
      for (
        var attempt = 0;
        transfer['status'] != 'complete' && attempt < 120;
        attempt++
      ) {
        if (transfer['status'] == 'failed') {
          throw StateError('تعذّر تجميع الملف. أعد المحاولة.');
        }
        if (!mounted || !widget.repository.current) return;
        setState(() => _progress = 'جارٍ تجهيز الملف للمعاينة…');
        await Future<void>.delayed(const Duration(seconds: 3));
        transfer = await widget.repository.read(
          'transfers/${transfer['id']}',
          cache: false,
        );
      }
      if (transfer['status'] != 'complete') {
        throw StateError(
          'ما زال الملف قيد التجهيز. أعد المعاينة لاحقًا لاستئناف العملية.',
        );
      }
      if (!mounted || !widget.repository.current) return;
      setState(() => _progress = 'جارٍ فحص الصفوف والصلاحيات…');
      if (_checking) {
        final uploadId = '${(transfer['upload'] as Map)['id']}';
        final query = Uri(
          queryParameters: {
            'identity_upload': uploadId,
            'metadata': '1',
            'format': 'xlsx',
          },
        ).query;
        final result = await widget.repository.session.adminRequest(
          'GET',
          'association/exports/beneficiaries?$query',
        );
        if (mounted)
          setState(() {
            _identityUpload = uploadId;
            _preview = result;
          });
        return;
      }
      final result = await widget.repository.session.adminRequest(
        'POST',
        'association/imports/${widget.module}/preview',
        data: {
          'upload_id': (transfer['upload'] as Map)['id'],
          'mode': _mode,
          'category_ids': [for (final row in _categories) row['id']],
          if (_deliveries) 'event_id': _event!['id'],
          if (_deliveries) 'reason': _reason.trim(),
        },
      );
      if (mounted) setState(() => _preview = result);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _exportCheck() async {
    setState(() {
      _busy = true;
      _error = null;
      _progress = 'جارٍ تجهيز الكشف…';
    });
    File? file;
    try {
      final directory = await getTemporaryDirectory();
      final folder = Directory(
        '${directory.path}/haq_exports/${widget.repository.store.account}',
      );
      await folder.create(recursive: true);
      file = File(
        '${folder.path}/${DateTime.now().microsecondsSinceEpoch}.xlsx',
      );
      final metadata = await widget.repository.session
          .downloadAssociationExport(
            'beneficiaries',
            file.path,
            filter: {'identity_upload': _identityUpload!, 'format': 'xlsx'},
          );
      if (!mounted || !widget.repository.current) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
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
      if (mounted)
        setState(() {
          _busy = false;
          _progress = null;
        });
    }
  }

  Future<void> _apply() async {
    if (!await workspaceConfirm(
      context,
      'تأكيد استيراد الكشف',
      'سيُضاف ${_preview!['creates']} سجل ويُحدّث ${_preview!['updates']} سجل. إذا تغيّر سجل منذ المعاينة، يتوقف الكشف كاملًا للمراجعة.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.submit(
        'POST',
        'imports/${widget.module}/apply',
        {'preview_id': _preview!['preview_id']},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['queued'] == true
                ? 'حُفظ تأكيد الاستيراد في طابور المزامنة. تابع نتيجته هناك.'
                : 'تم استيراد ${result['imported']} سجل.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _preview = null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = [
      for (final raw in widget.metadata['fields'] as List? ?? [])
        if ((raw as Map)['readonly'] != true &&
            !['file', 'password'].contains(raw['type']))
          Map<String, dynamic>.from(raw),
    ];
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text('استيراد ${widget.metadata['title'] ?? ''}'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const AssociationText(
              'اختر كشف CSV أو Excel. الصف الأول أسماء الأعمدة، والبيانات في الورقة الأولى. افحص المعاينة قبل التأكيد.',
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickFile,
              icon: const Icon(Icons.upload_file),
              label: Text(_file?.name ?? 'اختيار الكشف'),
            ),
            if (_deliveries) ...[
              ListTile(
                title: Text(
                  associationEnglishSelected(context)
                      ? 'Select event'
                      : 'اختيار الفعالية',
                ),
                subtitle: Text('${_event?['label'] ?? ''}'),
                onTap: _busy
                    ? null
                    : () async {
                        final rows =
                            await showModalBottomSheet<
                              List<Map<String, dynamic>>
                            >(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => AssociationLookupSheet(
                                repository: widget.repository,
                                module: 'events',
                                forModule: 'deliveries',
                                multiple: false,
                                selected: const [],
                              ),
                            );
                        if (mounted && rows != null && rows.isNotEmpty)
                          setState(() {
                            _event = rows.first;
                            _preview = null;
                          });
                      },
              ),
              TextField(
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: associationEnglishSelected(context)
                      ? 'Reason for imported delivery'
                      : 'سبب تسجيل الاستفادة من الكشف',
                ),
                onChanged: (value) => setState(() {
                  _reason = value;
                  _preview = null;
                }),
              ),
              Text(
                associationEnglishSelected(context)
                    ? 'The first column must contain national IDs.'
                    : 'العمود الأول هو رقم الهوية. تُتجاوز الاستفادة المسجلة مسبقًا.',
              ),
            ],
            if (!_deliveries)
              AssociationSearchableSelect<String>(
                initialValue: _mode,
                decoration: const InputDecoration(
                  label: AssociationText("طريقة الاستيراد"),
                ),
                items: [
                  const DropdownMenuItem(
                    value: 'create',
                    child: AssociationText('إضافة سجلات جديدة'),
                  ),
                  const DropdownMenuItem(
                    value: 'upsert',
                    child: AssociationText('تحديث حسب الهوية وإضافة الجديد'),
                  ),
                  if (widget.module == 'beneficiaries' &&
                      widget.metadata['can_export'] == true)
                    const DropdownMenuItem(
                      value: 'check',
                      child: AssociationText('فحص الهويات والاستفادة'),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _mode = value!;
                        _preview = null;
                      }),
              ),
            if (_checking)
              const AssociationText(
                'العمود الأول الاسم والثاني رقم الهوية. يتضمن الكشف عدد الاستفادات وآخر فعالية لأصحاب الطلبات والمرافقين.',
              ),
            if (widget.module == 'beneficiaries' && !_checking)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const AssociationText('فئات السجلات الجديدة'),
                subtitle: Text(
                  _categories.isEmpty
                      ? 'اختيار الفئات'
                      : _categories.map((row) => '${row['label']}').join('، '),
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: _busy ? null : _pickCategories,
              ),
            if (!_deliveries && !_checking)
              ExpansionTile(
                title: const AssociationText('أسماء الأعمدة المقبولة'),
                children: [
                  for (final field in fields)
                    ListTile(
                      dense: true,
                      title: Text('${field['label']}'),
                      subtitle: Text('${field['key']}'),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed:
                  _busy ||
                      _file == null ||
                      (_deliveries &&
                          (_event == null || _reason.trim().length < 3))
                  ? null
                  : _inspect,
              icon: const Icon(Icons.fact_check_outlined),
              label: const AssociationText('فحص ومعاينة'),
            ),
            if (_busy) ...[
              const LinearProgressIndicator(),
              if (_progress != null) Text(_progress!),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_preview != null && _checking) ...[
              const SizedBox(height: 16),
              Text('إجمالي الصفوف: ${_preview!['rows']}'),
              for (final raw in _preview!['sample'] as List? ?? [])
                Card(
                  child: ListTile(
                    title: Text(
                      '${(raw as Map)['الاسم']} · ${raw['رقم الهوية']}',
                    ),
                    subtitle: Text(
                      raw.entries
                          .skip(2)
                          .map((entry) => '${entry.key}: ${entry.value}')
                          .join('\n'),
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _busy || _identityUpload == null
                    ? null
                    : _exportCheck,
                child: const AssociationText('تصدير نتيجة الفحص Excel'),
              ),
            ],
            if (_preview != null && !_checking) ...[
              const SizedBox(height: 16),
              Text(
                'إجمالي الصفوف: ${_preview!['total_rows']} · صالح: ${_preview!['valid_rows']}',
              ),
              Text(
                'إضافة: ${_preview!['creates']} · تحديث: ${_preview!['updates']}',
              ),
              for (final raw in (_preview!['errors'] as List? ?? []).take(100))
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: Text('الصف ${(raw as Map)['row']}'),
                    subtitle: Text(
                      ((raw['errors'] as Map).values)
                          .map(
                            (value) =>
                                value is List ? value.join('، ') : '$value',
                          )
                          .join('\n'),
                    ),
                  ),
                ),
              if ((_preview!['errors'] as List? ?? []).length > 100)
                const AssociationText(
                  'تظهر أول 100 مشكلة. صحح الكشف ثم أعد فحصه.',
                ),
              if ((_preview!['sample'] as List? ?? []).isNotEmpty)
                const AssociationText('عينة من الصفوف الصالحة:'),
              for (final raw in _preview!['sample'] as List? ?? [])
                Card(
                  child: ListTile(
                    title: Text(
                      'الصف ${(raw as Map)['row']} · ${raw['id'] == null ? 'إضافة' : 'تحديث'}',
                    ),
                    subtitle: Text(
                      (raw['record'] as Map).entries
                          .map((entry) => '${entry.key}: ${entry.value}')
                          .join('\n'),
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _busy || _preview!['can_apply'] != true
                    ? null
                    : _apply,
                child: const AssociationText('تأكيد الاستيراد'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
