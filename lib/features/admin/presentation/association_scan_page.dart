import '../../association/presentation/association_labels.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../data/association_repository.dart';
import 'association_import_page.dart';
import 'admin_workspace_page.dart' show workspaceError;

class AssociationScanPage extends StatefulWidget {
  const AssociationScanPage({
    super.key,
    required this.repository,
    required this.mode,
  });
  final AssociationRepository repository;
  final String mode;
  @override
  State<AssociationScanPage> createState() => _AssociationScanPageState();
}

class _AssociationScanPageState extends State<AssociationScanPage> {
  final _code = TextEditingController();
  Map<String, dynamic>? _scan;
  List<Map<String, dynamic>> _events = [];
  String? _error, _preparing;
  bool _busy = false;
  String get module => widget.mode == 'delivery' ? 'deliveries' : 'attendance';
  @override
  void initState() {
    super.initState();
    unawaited(_loadEvents());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadEvents() async {
    try {
      final data = await widget.repository.read('scan-events/${widget.mode}');
      if (mounted) {
        setState(
          () => _events = [
            for (final raw in data['items'] as List)
              Map<String, dynamic>.from(raw as Map),
          ],
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _scanCode([String? code]) async {
    if (_busy) return;
    final value = (code ?? _code.text).trim();
    if (value.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _scan = null;
    });
    try {
      final data = await widget.repository.scan(widget.mode, value);
      if (mounted) setState(() => _scan = data);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _excuse(Map<String, dynamic> invitation) async {
    final reason = TextEditingController();
    final explanation = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          associationEnglishSelected(context)
              ? 'Record an excuse'
              : 'تسجيل اعتذار عن الحضور',
        ),
        content: TextField(
          controller: reason,
          decoration: InputDecoration(
            labelText: associationEnglishSelected(context)
                ? 'Reason'
                : 'سبب الاعتذار',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const AssociationText('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().length >= 3) {
                Navigator.pop(ctx, reason.text.trim());
              }
            },
            child: Text(
              associationEnglishSelected(context) ? 'Confirm' : 'تأكيد',
            ),
          ),
        ],
      ),
    );
    reason.dispose();
    if (explanation == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await widget.repository.submit(
        'POST',
        'attendance/excuse',
        {'invitation_id': invitation['id'], 'reason': explanation},
      );
      if (mounted) {
        setState(() {
          invitation['excused_at'] =
              result['excused_at'] ?? DateTime.now().toIso8601String();
          invitation['attended_at'] = null;
          if (result['queued'] == true) invitation['_pending'] = true;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _camera() async {
    final value = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(builder: (_) => const _AssociationCamera()),
    );
    if (value != null && mounted) {
      _code.text = value;
      await _scanCode(value);
    }
  }

  bool _active(Map event) {
    final now = DateTime.now();
    final start = DateTime.tryParse('${event['starts_at']}');
    final end = DateTime.tryParse('${event['ends_at']}');
    return event['active'] == true &&
        start != null &&
        end != null &&
        !start.isAfter(now) &&
        end.isAfter(now);
  }

  Future<void> _confirm(
    Map<String, dynamic> invitation, {
    bool override = false,
  }) async {
    if (_busy) return;
    final reason = TextEditingController();
    var notify = true;
    final person = _scan!['beneficiary'] as Map;
    final event = invitation['event'] as Map;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            widget.mode == 'delivery' ? 'تأكيد التسليم' : 'تأكيد الحضور',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${person['full_name']}'),
                Text('الهوية: ${person['national_id']}'),
                Text('${event['name']}'),
                if (override)
                  TextField(
                    controller: reason,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      label: AssociationText("سبب التسليم دون حضور *"),
                    ),
                  ),
                if (widget.mode == 'delivery')
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const AssociationText('إشعار المستفيد بالتسليم'),
                    value: notify,
                    onChanged: (value) => update(() => notify = value ?? true),
                  ),
                if (_scan!['_offline'] == true)
                  const AssociationText(
                    'ستُحفظ العملية على الجهاز ويعتمدها الخادم بعد الاتصال.',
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
                if (override && reason.text.trim().length < 3) return;
                Navigator.pop(ctx, true);
              },
              child: const AssociationText('تأكيد'),
            ),
          ],
        ),
      ),
    );
    final explanation = reason.text.trim();
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.submit(
        'POST',
        'confirm/${widget.mode}',
        {
          'invitation_id': invitation['id'],
          'identity_hash': person['identity_hash'],
          if (_scan!['scan_id'] != null) 'scan_id': _scan!['scan_id'],
          'override': override,
          if (override) 'reason': explanation,
          'send_notification': notify,
          if (invitation['offline_permit'] != null) ...{
            'occurred_at': DateTime.now().toUtc().toIso8601String(),
            'offline_permit': invitation['offline_permit'],
          },
        },
      );
      if (!mounted) return;
      setState(() {
        invitation['attended_at'] =
            result['attended_at'] ?? DateTime.now().toUtc().toIso8601String();
        if (widget.mode == 'delivery') invitation['delivered'] = true;
        invitation['_pending'] = result['queued'] == true;
      });
      await widget.repository.store.cache(
        widget.repository.scanKey(widget.mode, _code.text),
        _scan!,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['queued'] == true
                  ? 'حُفظت العملية للمزامنة.'
                  : result['already_applied'] == true
                  ? 'العملية مسجّلة مسبقًا.'
                  : 'تم التسجيل بنجاح.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepare(Map<String, dynamic> event) async {
    setState(() {
      _preparing = 'جارٍ تحميل المدعوين…';
      _error = null;
    });
    try {
      final count = await widget.repository.prepareEvent(
        widget.mode,
        event['id'] as int,
        onProgress: (count) {
          if (mounted) setState(() => _preparing = 'حُفظ $count ملف');
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حُفظ $count ملف مشفرًا للعمل دون اتصال.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _preparing = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.mode == 'delivery' ? 'التسليم والاستفادة' : 'تسجيل الحضور',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (module == 'deliveries' &&
            widget.repository.session.can('association.deliveries.import') &&
            widget.repository.session.can('association.deliveries.override') &&
            widget.repository.session.can('association.deliveries.confirm'))
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AssociationImportPage(
                        repository: widget.repository,
                        module: module,
                        metadata: {
                          'title': associationEnglishSelected(context)
                              ? 'Deliveries'
                              : 'كشوف الاستفادة',
                        },
                      ),
                    ),
                  ),
            icon: const Icon(Icons.file_upload_outlined),
            label: Text(
              associationEnglishSelected(context)
                  ? 'Import delivery sheet'
                  : 'استيراد كشف استفادة',
            ),
          ),
        if (widget.repository.session.can('association.$module.scan')) ...[
          FilledButton.icon(
            onPressed: _busy ? null : _camera,
            icon: const Icon(Icons.qr_code_scanner),
            label: const AssociationText('مسح رمز المستفيد'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            decoration: const InputDecoration(
              label: AssociationText("رقم الهوية أو الرمز — بحث يدوي"),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _scanCode(),
          ),
          TextButton.icon(
            onPressed: _busy ? null : _scanCode,
            icon: const Icon(Icons.search),
            label: const AssociationText('التحقق من الدعوة'),
          ),
        ],
        if (_busy || _preparing != null)
          const Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        if (_preparing != null) Text(_preparing!),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_scan != null) ...[
          if (_scan!['_offline'] == true)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: AssociationText(
                  'دون اتصال — الاعتماد النهائي بعد المزامنة.',
                ),
              ),
            ),
          if (_scan!['beneficiary'] is Map)
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text('${_scan!['beneficiary']['full_name']}'),
                subtitle: Text(
                  '${_scan!['beneficiary']['national_id']} · ${_scan!['beneficiary']['access_code'] ?? ''}',
                ),
              ),
            ),
          if ((_scan!['events'] as List? ?? []).isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(switch (_scan!['result']) {
                'invalid' => 'الرمز غير صالح.',
                'not_found' => 'لا يوجد ملف متاح لهذا الرمز ضمن نطاقك.',
                'not_cached' =>
                  'هذا الملف غير محفوظ على الجهاز. يلزم اتصال للتحقق منه.',
                'inactive_event' => 'انتهت الفعاليات المتاحة لهذا المستفيد.',
                _ => 'لا توجد دعوة متاحة لهذا المستفيد.',
              }),
            ),
          for (final raw in _scan!['events'] as List? ?? [])
            Builder(
              builder: (context) {
                final invitation = raw as Map<String, dynamic>;
                final event = invitation['event'] as Map;
                final delivered = invitation['delivered'] == true;
                final attended = invitation['attended_at'] != null;
                final active = _active(event);
                final done = widget.mode == 'delivery' ? delivered : attended;
                final canConfirm = widget.repository.session.can(
                  'association.$module.confirm',
                );
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${event['name']}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text('${event['location'] ?? ''}'),
                        Text(
                          delivered
                              ? 'تم التسليم'
                              : invitation['excused_at'] != null
                              ? (associationEnglishSelected(context)
                                    ? 'Excused'
                                    : 'معتذر')
                              : attended
                              ? 'مسجّل الحضور'
                              : 'لم يسجّل الحضور',
                        ),
                        if (invitation['_pending'] == true)
                          const AssociationText('بانتظار المزامنة'),
                        if (!active)
                          const AssociationText('الفعالية غير نشطة الآن.'),
                        if (canConfirm)
                          FilledButton(
                            onPressed:
                                !active ||
                                    done ||
                                    _busy ||
                                    widget.mode == 'delivery' && !attended
                                ? null
                                : () => _confirm(invitation),
                            child: Text(
                              done
                                  ? 'مسجّل مسبقًا'
                                  : widget.mode == 'delivery'
                                  ? 'تسليم المساعدة'
                                  : 'تسجيل الحضور',
                            ),
                          ),
                        if (widget.mode == 'attendance' &&
                            canConfirm &&
                            active &&
                            !delivered &&
                            invitation['excused_at'] == null)
                          OutlinedButton(
                            onPressed: _busy ? null : () => _excuse(invitation),
                            child: Text(
                              associationEnglishSelected(context)
                                  ? 'Record excuse'
                                  : 'تسجيل اعتذار',
                            ),
                          ),
                        if (widget.mode == 'delivery' &&
                            !attended &&
                            !delivered &&
                            widget.repository.session.can(
                              'association.deliveries.override',
                            ))
                          TextButton(
                            onPressed: !active || _busy
                                ? null
                                : () => _confirm(invitation, override: true),
                            child: const AssociationText(
                              'استثناء مصرح — تسليم دون حضور',
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (_scan!['nearest_event'] is Map)
            Text(
              'أقرب فعالية قادمة: ${_scan!['nearest_event']['event']['name']}',
            ),
        ],
        const SizedBox(height: 24),
        AssociationText(
          'الفعاليات والمدعوون',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const AssociationText(
          'حمّل قائمة الفعالية قبل بدء العمل دون اتصال. تُحفظ الملفات مشفرة لهذا الحساب فقط.',
        ),
        for (final event in _events)
          Card(
            child: ListTile(
              title: Text('${event['name']}'),
              subtitle: Text(event['active'] == true ? 'نشطة' : 'قادمة'),
              trailing:
                  widget.repository.session.can('association.$module.scan')
                  ? IconButton(
                      tooltip: 'تجهيز للعمل دون اتصال',
                      onPressed: _preparing != null
                          ? null
                          : () => _prepare(event),
                      icon: const Icon(Icons.download_outlined),
                    )
                  : null,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _ParticipantsPage(
                    repository: widget.repository,
                    mode: widget.mode,
                    event: event,
                    onSelect: (person) {
                      Navigator.pop(context);
                      _code.text = '${person['national_id']}';
                      unawaited(_scanCode());
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ParticipantsPage extends StatefulWidget {
  const _ParticipantsPage({
    required this.repository,
    required this.mode,
    required this.event,
    required this.onSelect,
  });
  final AssociationRepository repository;
  final String mode;
  final Map event;
  final void Function(Map person) onSelect;
  @override
  State<_ParticipantsPage> createState() => _ParticipantsPageState();
}

class _ParticipantsPageState extends State<_ParticipantsPage> {
  Map<String, dynamic>? _data;
  String _query = '';
  String? _error;
  int _page = 1, _generation = 0;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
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
    try {
      final data = await widget.repository.read(
        'events/${widget.event['id']}/participants/${widget.mode}?page=$_page&q=${Uri.encodeQueryComponent(_query)}',
      );
      if (mounted && generation == _generation) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = workspaceError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.event['name']}')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          decoration: const InputDecoration(
            label: AssociationText("البحث بالاسم أو الهوية"),
          ),
          onChanged: (value) {
            _query = value;
            _page = 1;
            _timer?.cancel();
            _timer = Timer(const Duration(milliseconds: 400), _load);
          },
        ),
        if (_error != null) Text(_error!),
        if (_data?['_cached_at'] != null)
          const AssociationText('قائمة محفوظة دون اتصال'),
        for (final row in _data?['items'] as List? ?? [])
          ListTile(
            title: Text('${row['beneficiary']['full_name']}'),
            subtitle: Text('${row['beneficiary']['national_id']}'),
            trailing: Icon(
              row['delivered'] == true
                  ? Icons.done_all
                  : row['attended_at'] != null
                  ? Icons.how_to_reg
                  : Icons.person_outline,
            ),
            onTap:
                widget.repository.session.can(
                  widget.mode == 'delivery'
                      ? 'association.deliveries.scan'
                      : 'association.attendance.scan',
                )
                ? () => widget.onSelect(row['beneficiary'] as Map)
                : null,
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
  );
}

class _AssociationCamera extends StatefulWidget {
  const _AssociationCamera();
  @override
  State<_AssociationCamera> createState() => _AssociationCameraState();
}

class _AssociationCameraState extends State<_AssociationCamera> {
  bool _detected = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const AssociationText('مسح رمز المستفيد')),
    body:
        !kIsWeb &&
            [
              TargetPlatform.windows,
              TargetPlatform.linux,
            ].contains(defaultTargetPlatform)
        ? const Center(
            child: AssociationText(
              'المسح بالكاميرا متاح على الهاتف. استخدم البحث اليدوي على هذا الجهاز.',
            ),
          )
        : MobileScanner(
            onDetect: (capture) {
              if (_detected) return;
              final code = capture.barcodes.firstOrNull?.rawValue;
              if (code == null || code.isEmpty) return;
              _detected = true;
              Navigator.pop(context, code);
            },
          ),
  );
}
