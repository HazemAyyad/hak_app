import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/association_repository.dart';
import 'association_record_action.dart';
import '../../association/presentation/association_formats.dart';
import '../../association/presentation/association_guard.dart';
import 'admin_workspace_page.dart' show workspaceError, workspaceConfirm;

class AssociationSystemPage extends StatefulWidget {
  const AssociationSystemPage({
    super.key,
    required this.repository,
    required this.module,
    required this.title,
  });
  final AssociationRepository repository;
  final String module, title;
  @override
  State<AssociationSystemPage> createState() => _AssociationSystemPageState();
}

class _AssociationSystemPageState extends State<AssociationSystemPage> {
  static const settingLabels = {
    'contact_phone': 'هاتف التواصل',
    'contact_email': 'بريد التواصل',
    'support_instructions': 'تعليمات الدعم بالعربية',
    'support_instructions_en': 'تعليمات الدعم بالإنجليزية',
    'event_reminder_minutes': 'مدة تذكير الفعالية الافتراضية بالدقائق',
  };
  final _controllers = <String, TextEditingController>{};
  List<String>? _countries;
  final _form = GlobalKey<FormState>();
  Map<String, dynamic>? _data;
  String? _error, _status;
  String _query = '';
  int _page = 1, _generation = 0;
  bool _loading = true,
      _saving = false,
      _dirty = false,
      _allowPop = false,
      _queued = false;
  Timer? _debounce;
  bool get _settings => widget.module == 'settings';
  bool get _devices => widget.module == 'sessions';
  bool get _usage => widget.module == 'usage';
  @override
  void initState() {
    super.initState();
    for (final key in settingLabels.keys) {
      _controllers[key] = TextEditingController();
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    for (final value in _controllers.values) {
      value.dispose();
    }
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
        queryParameters: {'page': '$_page', 'q': _query, 'status': ?_status},
      ).query;
      final path = _settings || _usage
          ? widget.module
          : _devices
          ? 'devices?$query'
          : 'records/${widget.module}?$query';
      final data = await widget.repository.read(path);
      if (!mounted || generation != _generation) return;
      if (_settings) {
        for (final entry in _controllers.entries) {
          entry.value.text = '${(data['record'] as Map?)?[entry.key] ?? ''}';
        }
      }
      setState(() {
        _data = data;
        _countries = null;
        _loading = false;
        _dirty = false;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    if (_dirty &&
        !await workspaceConfirm(
          context,
          'تعديلات غير محفوظة',
          'تجاهل التعديلات الحالية وتحديث البيانات؟',
        )) {
      return;
    }
    if (mounted) await _load();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final record = {
        if (_countries != null) 'beneficiary_allowed_countries': _countries,
        for (final entry in _controllers.entries)
          if (entry.value.text.trim() !=
              '${(_data!['record'] as Map?)?[entry.key] ?? ''}')
            entry.key: entry.value.text.trim().isEmpty
                ? null
                : entry.value.text.trim(),
      };
      final data = await widget.repository.submit('PUT', 'settings', {
        'expected_revision': _data!['revision'],
        'record': record,
      });
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _queued = data['queued'] == true;
        if (!_queued) _data = data;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _queued
                ? 'حُفظ التعديل للمزامنة. تابع نتيجته في طابور المزامنة.'
                : 'تم حفظ الإعدادات.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _value(dynamic value) {
    if (value == null) return '—';
    if (value is String) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map || decoded is List) {
          return const JsonEncoder.withIndent('  ').convert(decoded);
        }
      } catch (_) {}
    }
    return '$value';
  }

  Future<void> _editCountries() async {
    final selected =
        (_countries ??
                List<String>.from(
                  (_data!['record'] as Map?)?['beneficiary_allowed_countries']
                          as List? ??
                      [],
                ))
            .toSet();
    final options = _data!['country_options'] as List;
    final english = associationEnglishSelected(context);
    String query = '';
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            english
                ? 'Allowed beneficiary countries'
                : 'الدول المسموحة للمستفيدين',
          ),
          content: SizedBox(
            width: 440,
            height: 440,
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    labelText: english ? 'Search countries' : 'البحث عن دولة',
                  ),
                  onChanged: (value) =>
                      update(() => query = value.trim().toLowerCase()),
                ),
                CheckboxListTile(
                  title: Text(english ? 'All countries' : 'جميع الدول'),
                  value: selected.isEmpty,
                  onChanged: (checked) {
                    if (checked == true) update(selected.clear);
                  },
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final country in options)
                        if ('${country['name']} ${country['name_ar']} ${country['code']}'
                            .toLowerCase()
                            .contains(query))
                          CheckboxListTile(
                            title: Text(
                              '${country[english ? 'name' : 'name_ar']}',
                            ),
                            subtitle: Text('${country['code']}'),
                            value: selected.contains(country['code']),
                            onChanged: (checked) => update(() {
                              if (checked == true) {
                                selected.add(country['code'] as String);
                              } else {
                                selected.remove(country['code']);
                              }
                            }),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(english ? 'Cancel' : 'إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, selected.toList()..sort()),
              child: Text(english ? 'Apply' : 'اعتماد'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted)
      setState(() {
        _countries = result;
        _dirty = true;
      });
  }

  List<Widget> _settingsContent() => [
    Form(
      key: _form,
      child: Column(
        children: [
          for (final entry in settingLabels.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextFormField(
                key: ValueKey('setting-${entry.key}'),
                controller: _controllers[entry.key],
                enabled: _data!['can_edit'] == true && !_saving && !_queued,
                minLines: entry.key.startsWith('support_') ? 3 : 1,
                maxLines: entry.key.startsWith('support_') ? 5 : 1,
                keyboardType: entry.key == 'contact_email'
                    ? TextInputType.emailAddress
                    : entry.key == 'contact_phone'
                    ? TextInputType.phone
                    : entry.key == 'event_reminder_minutes'
                    ? TextInputType.number
                    : TextInputType.multiline,
                decoration: InputDecoration(
                  labelText: associationText(context, entry.value),
                  border: const OutlineInputBorder(),
                ),
                validator: (value) =>
                    entry.key == 'event_reminder_minutes' &&
                        value!.trim().isNotEmpty &&
                        ((int.tryParse(value.trim()) ?? 0) < 1 ||
                            (int.tryParse(value.trim()) ?? 0) > 525600)
                    ? (associationEnglishSelected(context)
                          ? 'Enter a valid number of minutes'
                          : 'أدخل مدة صحيحة بالدقائق')
                    : entry.key == 'contact_email' &&
                          value!.trim().isNotEmpty &&
                          !RegExp(
                            r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                          ).hasMatch(value.trim())
                    ? 'أدخل بريدًا صالحًا'
                    : null,
                onChanged: (_) => setState(
                  () => _dirty =
                      _countries != null ||
                      _controllers.entries.any(
                        (e) =>
                            e.value.text.trim() !=
                            '${(_data!['record'] as Map?)?[e.key] ?? ''}',
                      ),
                ),
              ),
            ),
        ],
      ),
    ),
    if (_data!['country_options'] is List)
      ListTile(
        leading: const Icon(Icons.public),
        title: Text(
          associationEnglishSelected(context)
              ? 'Allowed beneficiary countries'
              : 'الدول المسموحة للمستفيدين',
        ),
        subtitle: Text(() {
          final countries =
              _countries ??
              List<String>.from(
                (_data!['record'] as Map?)?['beneficiary_allowed_countries']
                        as List? ??
                    [],
              );
          if (countries.isEmpty)
            return associationEnglishSelected(context)
                ? 'All countries'
                : 'جميع الدول';
          final key = associationEnglishSelected(context) ? 'name' : 'name_ar';
          final names = {
            for (final country in _data!['country_options'] as List)
              country['code']: country[key],
          };
          return countries.map((code) => names[code] ?? code).join('، ');
        }()),
        onTap: _data!['can_edit'] == true && !_saving && !_queued
            ? _editCountries
            : null,
      ),
    if (_data!['can_edit'] == true)
      FilledButton.icon(
        onPressed: !_dirty || _saving || _queued ? null : _save,
        icon: const Icon(Icons.save_outlined),
        label: const AssociationText('حفظ الإعدادات'),
      ),
    const SizedBox(height: 20),
    const AssociationText(
      'حالة الخدمات',
      style: TextStyle(fontWeight: FontWeight.bold),
    ),
    for (final raw in _data!['services'] as List? ?? [])
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: AssociationText('${(raw as Map)['label']}'),
        subtitle: Text(
          raw.containsKey('ready')
              ? raw['ready'] == true
                    ? 'الربط مهيأ'
                    : 'الربط غير مهيأ'
              : raw['last_run'] == null
              ? 'لم يُسجّل تشغيل بعد'
              : associationDateTime(context, raw['last_run']),
        ),
        trailing: Icon(
          raw.containsKey('ready')
              ? raw['ready'] == true
                    ? Icons.check_circle_outline
                    : Icons.info_outline
              : Icons.schedule,
        ),
      ),
    const Divider(),
    Text(
      'حد حجم المرفقات: ${_data!['attachment_max_bytes'] == null ? 'مفتوح' : '${_data!['attachment_max_bytes']} بايت'}',
    ),
    Text('أجهزة المستفيد المسموحة: ${_data!['beneficiary_device_limit']}'),
    Text('مدة الفعالية الافتراضية: ${_data!['event_duration_hours']} ساعة'),
  ];

  List<Widget> _usageContent() => [
    Text('آخر تحديث: ${associationDateTime(context, _data!['as_of'])}'),
    Text(
      'النشاط الحالي محسوب خلال ${_data!['presence_window_minutes']} دقائق.',
    ),
    const SizedBox(height: 12),
    for (final raw in _data!['metrics'] as List? ?? [])
      Card(
        child: ListTile(
          title: AssociationText('${(raw as Map)['label']}'),
          subtitle: raw['note'] == null
              ? null
              : AssociationText('${raw['note']}'),
          trailing: Text(
            raw['value'] == null ? 'غير متاح' : '${raw['value']}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ),
    const SizedBox(height: 16),
    const AssociationText(
      'الحسابات التي استخدمت التطبيق خلال آخر 14 يومًا',
      style: TextStyle(fontWeight: FontWeight.bold),
    ),
    for (final raw in _data!['daily'] as List? ?? [])
      ListTile(
        dense: true,
        title: Text('${(raw as Map)['day']}'),
        trailing: Text('${raw['accounts']}'),
      ),
  ];

  Future<void> _device(Map<String, dynamic> row) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AssociationGuard(
          session: widget.repository.session,
          account: widget.repository.store.account,
          admin: true,
          child: AssociationDevicePage(
            repository: widget.repository,
            id: (row['id'] as num).toInt(),
          ),
        ),
      ),
    );
    if (changed == true && mounted) await _load();
  }

  List<Widget> _listContent() => [
    TextField(
      decoration: InputDecoration(
        labelText: _devices ? 'البحث باسم الحساب أو الجهاز' : 'البحث في السجل',
        prefixIcon: const Icon(Icons.search),
      ),
      onChanged: (value) {
        _query = value;
        _page = 1;
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 400), _load);
      },
    ),
    if (_devices)
      AssociationSearchableSelect<String>(
        initialValue: _status,
        decoration: const InputDecoration(
          label: AssociationText("حالة الجهاز"),
        ),
        items: const [
          DropdownMenuItem(value: null, child: AssociationText('الكل')),
          DropdownMenuItem(value: 'active', child: AssociationText('مرتبط')),
          DropdownMenuItem(value: 'revoked', child: AssociationText('مفصول')),
        ],
        onChanged: (value) {
          _status = value;
          _page = 1;
          unawaited(_load());
        },
      ),
    const SizedBox(height: 12),
    Text('عدد النتائج: ${_data!['total'] ?? 0}'),
    if ((_data!['items'] as List? ?? []).isEmpty)
      const Padding(
        padding: EdgeInsets.all(24),
        child: AssociationText('لا توجد نتائج مطابقة.'),
      ),
    for (final raw in _data!['items'] as List? ?? [])
      Builder(
        builder: (context) {
          final row = Map<String, dynamic>.from(raw as Map);
          if (_devices) {
            return Card(
              child: ListTile(
                title: Text(
                  '${row['name'] ?? 'حساب ${row['account_id']}'} · ${row['label'] ?? row['platform']}',
                ),
                subtitle: Text(
                  '${row['revoked_at'] == null ? 'مرتبط' : 'مفصول'} · آخر ظهور: ${associationDateTime(context, row['last_seen_at'])}',
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _device(row),
              ),
            );
          }
          return Card(
            child: ExpansionTile(
              title: Text(
                widget.module == 'audit'
                    ? '${row['action']} · ${row['module']} · ${row['record_id'] ?? ''}'
                    : '${row['mode']} · ${row['result']}',
              ),
              subtitle: Text(associationDateTime(context, row['created_at'])),
              childrenPadding: const EdgeInsets.all(16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in row.entries.where(
                  (e) => !e.key.startsWith('_') && e.value != null,
                ))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SelectableText(
                      '${entry.key}: ${_value(entry.value)}',
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: _page <= 1 || _loading
              ? null
              : () {
                  _page--;
                  unawaited(_load());
                },
          child: const AssociationText('السابق'),
        ),
        Text('صفحة $_page'),
        TextButton(
          onPressed: _data!['has_more'] != true || _loading
              ? null
              : () {
                  _page++;
                  unawaited(_load());
                },
          child: const AssociationText('التالي'),
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty || _allowPop,
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop || !mounted) return;
      if (await workspaceConfirm(
            context,
            'تعديلات غير محفوظة',
            'مغادرة الإعدادات دون حفظ التعديلات؟',
          ) &&
          mounted) {
        setState(() => _allowPop = true);
        if (context.mounted) Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            onPressed: _loading || _saving || _queued ? null : _refresh,
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _queued ? () async {} : _refresh,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_loading || _saving) const LinearProgressIndicator(),
            if (_data?['_cached_at'] != null)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: AssociationText(
                    'نسخة محفوظة دون اتصال. قد تتغير البيانات عند المزامنة.',
                  ),
                ),
              ),
            if (_queued)
              const AssociationText(
                'تعديل الإعدادات بانتظار المزامنة. تابع نتيجته من طابور المزامنة.',
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_data != null)
              ...(_settings
                  ? _settingsContent()
                  : _usage
                  ? _usageContent()
                  : _listContent()),
          ],
        ),
      ),
    ),
  );
}

class AssociationDevicePage extends StatefulWidget {
  const AssociationDevicePage({
    super.key,
    required this.repository,
    required this.id,
  });
  final AssociationRepository repository;
  final int id;
  @override
  State<AssociationDevicePage> createState() => _AssociationDevicePageState();
}

class _AssociationDevicePageState extends State<AssociationDevicePage> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false, _queued = false;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await widget.repository.read('devices/${widget.id}');
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _revoke() async {
    final input = await showAssociationRecordAction(
      context,
      action: 'revoke',
      record: {},
      fields: [
        {
          'key': 'reason',
          'label': 'سبب فك الارتباط',
          'type': 'textarea',
          'required': true,
          'max_length': 2000,
        },
      ],
      explanation:
          'سيخرج الحساب من جلسات هذا الجهاز. يمكنه بعد ذلك تسجيل الدخول من جهاز جديد.',
    );
    final text = input?['reason'] as String?;
    if (text == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.submit(
        'POST',
        'devices/${widget.id}/revoke',
        {'account_id': (_data!['record'] as Map)['account_id'], 'reason': text},
      );
      if (!mounted) return;
      if (result['queued'] == true) {
        setState(() => _queued = true);
      } else {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = _data?['record'] as Map?;
    return Scaffold(
      appBar: AppBar(title: const AssociationText('تفاصيل الجهاز')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_data == null && _error == null || _busy)
            const LinearProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_data?['_cached_at'] != null)
            const AssociationText('نسخة محفوظة دون اتصال.'),
          if (row != null) ...[
            ListTile(
              title: Text('${row['name'] ?? 'حساب ${row['account_id']}'}'),
              subtitle: Text('رقم الحساب: ${row['account_id']}'),
            ),
            for (final entry in {
              'اسم الجهاز': row['label'],
              'النظام': row['platform'],
              'الحالة': row['revoked_at'] == null ? 'مرتبط' : 'مفصول',
              'آخر ظهور': associationDateTime(context, row['last_seen_at']),
              'تاريخ الربط': associationDateTime(context, row['created_at']),
              'تاريخ الفصل': associationDateTime(context, row['revoked_at']),
              'جلسات مرتبطة بهذا الجهاز': _data!['active_sessions'],
              'حد أجهزة الحساب': _data!['device_limit'] ?? 'مفتوح',
              'تسجيل إشعارات الهاتف': row['push_registered'] == true
                  ? 'مسجل'
                  : 'غير مسجل',
            }.entries)
              ListTile(
                title: AssociationText(entry.key),
                subtitle: AssociationText('${entry.value ?? '—'}'),
              ),
            if (_queued)
              const AssociationText(
                'طلب فك الارتباط بانتظار المزامنة. لم يُؤكَّد فصل الجهاز بعد.',
              ),
            if (_data!['can_revoke'] == true && row['revoked_at'] == null)
              FilledButton.icon(
                onPressed: _busy || _queued ? null : _revoke,
                icon: const Icon(Icons.link_off),
                label: const AssociationText('فك ارتباط الجهاز'),
              ),
          ],
        ],
      ),
    );
  }
}
