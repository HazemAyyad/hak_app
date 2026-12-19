import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../data/association_repository.dart';
import 'admin_workspace_page.dart' show workspaceError;

class AssociationReportPage extends StatefulWidget {
  const AssociationReportPage({
    super.key,
    required this.repository,
    required this.module,
    required this.title,
  });
  final AssociationRepository repository;
  final String module, title;
  @override
  State<AssociationReportPage> createState() => _AssociationReportPageState();
}

class _AssociationReportPageState extends State<AssociationReportPage> {
  Map<String, dynamic>? _data;
  String? _error;
  String _query = '', _status = '';
  DateTimeRange? _dates;
  bool _loading = true, _exporting = false, _hasStatus = false;
  int _generation = 0;
  Timer? _debounce;
  Map<String, String> get _filter => {
    if (_query.trim().isNotEmpty) 'q': _query.trim(),
    if (_status.trim().isNotEmpty) 'status': _status.trim(),
    if (_dates != null)
      'from': _dates!.start.toIso8601String().split('T').first,
    if (_dates != null) 'to': _dates!.end.toIso8601String().split('T').first,
  };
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
      _data = null;
    });
    try {
      final query = Uri(queryParameters: {..._filter, 'metadata': '1'}).query;
      final data = await widget.repository.read(
        'exports/${widget.module}?$query',
        cache: false,
      );
      if (mounted && generation == _generation) {
        setState(() {
          _data = data;
          _loading = false;
          _hasStatus = (data['columns'] as List? ?? []).contains('status');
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

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _load);
  }

  Future<void> _pickDates() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _dates,
      helpText: 'فترة إنشاء السجلات',
    );
    if (picked != null && mounted) {
      setState(() => _dates = picked);
      await _load();
    }
  }

  Future<void> _export(String format) async {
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
            filter: {..._filter, 'format': format},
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
    appBar: AppBar(title: Text(widget.title)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.module != 'usage') ...[
          TextField(
            enabled: !_exporting,
            maxLength: 120,
            decoration: const InputDecoration(
              label: AssociationText("البحث ضمن التقرير"),
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) {
              _query = v;
              _changed();
            },
          ),
          if (_hasStatus)
            TextField(
              enabled: !_exporting,
              maxLength: 80,
              decoration: const InputDecoration(
                label: AssociationText("الحالة — فارغ لجميع الحالات"),
              ),
              onChanged: (v) {
                _status = v;
                _changed();
              },
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _exporting ? null : _pickDates,
                icon: const Icon(Icons.date_range),
                label: Text(
                  _dates == null
                      ? 'تحديد فترة إنشاء السجلات'
                      : '${_filter['from']} — ${_filter['to']}',
                ),
              ),
              if (_dates != null)
                TextButton(
                  onPressed: _exporting
                      ? null
                      : () {
                          setState(() => _dates = null);
                          unawaited(_load());
                        },
                  child: const AssociationText('إلغاء الفترة'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (_loading || _exporting) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_data != null) ...[
          Text(
            'عدد النتائج: ${_data!['rows']}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const AssociationText(
            'المعاينة تعرض أول 20 سجلًا. التصدير يشمل كل النتائج المطابقة ضمن صلاحياتك، وقد يتغير الكشف إذا عُدّلت البيانات.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _exporting || _loading ? null : () => _export('xlsx'),
            icon: const Icon(Icons.download_outlined),
            label: Text(
              associationEnglishSelected(context)
                  ? 'Download / share Excel'
                  : 'تنزيل / مشاركة كشف Excel',
            ),
          ),
          OutlinedButton.icon(
            onPressed: _exporting || _loading ? null : () => _export('csv'),
            icon: const Icon(Icons.download_outlined),
            label: const AssociationText('تنزيل / مشاركة كشف CSV'),
          ),
          for (final raw in _data!['sample'] as List? ?? [])
            Card(
              child: ExpansionTile(
                title: Text(
                  '${(raw as Map)['full_name'] ?? raw['title'] ?? raw['label'] ?? raw['subject'] ?? raw['name'] ?? 'سجل ${raw['id']}'}',
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                childrenPadding: const EdgeInsets.all(16),
                children: [
                  for (final column in _data!['columns'] as List)
                    if (raw[column] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SelectableText('$column: ${raw[column]}'),
                      ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
