import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/association_repository.dart';
import 'association_copy_preference.dart';
import 'association_audience_editor.dart';
import 'association_records_page.dart';
import 'admin_workspace_page.dart' show workspaceError;

class AssociationInvitationEditor extends StatefulWidget {
  const AssociationInvitationEditor({
    super.key,
    required this.repository,
    required this.event,
  });
  final AssociationRepository repository;
  final Map<String, dynamic> event;
  @override
  State<AssociationInvitationEditor> createState() =>
      _AssociationInvitationEditorState();
}

class _AssociationInvitationEditorState
    extends State<AssociationInvitationEditor> {
  Map<String, dynamic> _audience = {};
  String _channel = 'app';
  Map<String, dynamic>? _preview;
  final _ack = <int>{};
  String? _error;
  bool _busy = false;
  int? _nominationCount, _recentBenefitDays;
  bool _excludeRecent = true;
  final _form = GlobalKey<FormState>();
  void _changed() => setState(() {
    _preview = null;
    _ack.clear();
  });
  Future<void> _previewRecipients() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _preview = null;
      _ack.clear();
    });
    try {
      final data = await widget.repository.session.adminRequest(
        'POST',
        'association/events/${widget.event['id']}/invitation-preview',
        data: {
          'audience': _audience,
          'channel': _channel,
          if (_nominationCount != null) 'nomination_count': _nominationCount,
          if (_recentBenefitDays != null)
            'recent_benefit_days': _recentBenefitDays,
          'exclude_recent_beneficiaries': _excludeRecent,
        },
      );
      if (mounted) setState(() => _preview = data);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _flagged() async {
    final rows = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: widget.repository,
        module: 'beneficiaries',
        forModule: 'events',
        multiple: true,
        selected: List<int>.from(
          _audience['include_flagged_ids'] as List? ?? [],
        ),
      ),
    );
    if (rows != null && mounted) {
      _audience['include_flagged_ids'] = [for (final row in rows) row['id']];
      _changed();
    }
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.submit(
        'POST',
        'events/${widget.event['id']}/invite',
        {
          'preview_id': _preview!['preview_id'],
          'flagged_ack_ids': _ack.toList(),
        },
      );
      if (mounted &&
          widget.repository.current &&
          result['queued'] != true &&
          result['copy_message'] is String) {
        await Clipboard.setData(
          ClipboardData(text: result['copy_message'] as String),
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['queued'] == true
                  ? 'حُفظ طلب الدعوات للمزامنة. قد تحتاج معاينة جديدة عند الاتصال.'
                  : 'أُنشئت ${result['invitations_created']} دعوة. إشعارات التطبيق في طابور الإرسال.',
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _preview = null;
          _ack.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final included = [
      for (final row in _preview?['included_flagged'] as List? ?? [])
        row as Map,
    ];
    final capacityFits =
        _preview == null ||
        _preview!['remaining'] == null ||
        (_preview!['recipient_count'] as num) <=
            (_preview!['remaining'] as num);
    return Scaffold(
      appBar: AppBar(title: const AssociationText('استهداف دعوات الفعالية')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${widget.event['name']}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('${widget.event['invitation_message'] ?? ''}'),
            const SizedBox(height: 20),
            const AssociationText(
              'المعاينة تستبعد المدعوين سابقًا ومن عليهم حظر أو ملاحظات. الاعتذار أو عدم الرد لا يرسل دعوات بديلة تلقائيًا.',
            ),
            AssociationAudienceEditor(
              repository: widget.repository,
              forModule: 'events',
              value: _audience,
              enabled: !_busy,
              onChanged: (value) {
                _audience = value;
                _changed();
              },
            ),
            TextFormField(
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: associationEnglishSelected(context)
                    ? 'Random nomination count (optional)'
                    : 'عدد المرشحين عشوائيًا (اختياري)',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                final count = int.tryParse(value);
                return count == null || count < 1 || count > 5000
                    ? associationEnglishSelected(context)
                          ? 'Enter 1–5000'
                          : 'أدخل عددًا من 1 إلى 5000'
                    : null;
              },
              onChanged: (value) {
                _nominationCount = int.tryParse(value);
                _changed();
              },
            ),
            TextFormField(
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: associationEnglishSelected(context)
                    ? 'Previous benefit period in days (optional)'
                    : 'مدة الاستفادة السابقة بالأيام (اختياري)',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                final days = int.tryParse(value);
                return days == null || days < 1 || days > 3650
                    ? associationEnglishSelected(context)
                          ? 'Enter 1–3650'
                          : 'أدخل عددًا من 1 إلى 3650'
                    : null;
              },
              onChanged: (value) {
                _recentBenefitDays = int.tryParse(value);
                _changed();
              },
            ),
            SwitchListTile(
              title: Text(
                associationEnglishSelected(context)
                    ? 'Exclude recent beneficiaries'
                    : 'استبعاد من استفاد خلال المدة المحددة',
              ),
              value: _excludeRecent,
              onChanged: _busy || _recentBenefitDays == null
                  ? null
                  : (value) {
                      _excludeRecent = value;
                      _changed();
                    },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const AssociationText('مستفيدون مستثنون من منع الإرسال'),
              subtitle: Text(
                '${(_audience['include_flagged_ids'] as List? ?? []).length} شخص — يلزم تأكيد كل شخص في المعاينة',
              ),
              onTap: _busy ? null : _flagged,
              trailing: const Icon(Icons.warning_amber),
            ),
            AssociationSearchableSelect<String>(
              initialValue: _channel,
              decoration: const InputDecoration(
                label: AssociationText("طريقة الدعوة"),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'app',
                  child: AssociationText('إشعار داخل حساب التطبيق'),
                ),
                DropdownMenuItem(
                  value: 'manual',
                  child: AssociationText('تسجيل دعوة يدويًا دون إشعار'),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      _channel = value!;
                      _changed();
                    },
            ),
            const SizedBox(height: 20),
            AssociationCopyPreference(
              repository: widget.repository,
              enabled: !_busy,
              onChanged: (_) {},
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _previewRecipients,
              icon: const Icon(Icons.preview_outlined),
              label: const AssociationText('معاينة المستهدفين والسعة'),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_preview != null) ...[
              const Divider(),
              Text('الدعوات الجديدة: ${_preview!['recipient_count']}'),
              Text('المدعوون حاليًا: ${_preview!['occupied']}'),
              Text('السعة المتبقية: ${_preview!['remaining'] ?? 'دون حد'}'),
              if (_preview!['eligible_count'] != null)
                Text(
                  '${associationEnglishSelected(context) ? 'Eligible candidates' : 'عدد المؤهلين للترشيح'}: ${_preview!['eligible_count']}',
                ),
              for (final person
                  in _preview!['recent_beneficiaries'] as List? ?? [])
                ListTile(
                  leading: const Icon(Icons.warning_amber),
                  title: Text('${person['full_name']}'),
                  subtitle: Text(
                    associationEnglishSelected(context)
                        ? 'Received benefits during the selected period'
                        : 'استفاد خلال المدة المحددة',
                  ),
                ),
              if (_preview!['not_linked_to_app'] != null)
                Text(
                  'مستفيدون غير مرتبطين بحساب تطبيق ضمن الفلاتر: ${_preview!['not_linked_to_app']} — لن تصلهم دعوة عبر هذا المسار.',
                ),
              for (final person in _preview!['sample'] as List)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${person['full_name']}'),
                  subtitle: Text('${person['national_id']}'),
                ),
              for (final person in included)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('تأكيد إدراج ${person['full_name']}'),
                  subtitle: Text(
                    '${person['blocked_reason'] ?? 'راجع الملاحظات المسجلة في ملف المستفيد.'}',
                  ),
                  value: _ack.contains(person['id']),
                  onChanged: (value) => setState(() {
                    value == true
                        ? _ack.add(person['id'] as int)
                        : _ack.remove(person['id']);
                  }),
                ),
              if (!capacityFits)
                const AssociationText(
                  'العدد يتجاوز سعة الفعالية. ضيّق الفلاتر وأعد المعاينة.',
                ),
              FilledButton(
                onPressed:
                    _busy ||
                        !capacityFits ||
                        (_preview!['recipient_count'] as num) < 1 ||
                        !included.every((person) => _ack.contains(person['id']))
                    ? null
                    : _send,
                child: const AssociationText('تأكيد إنشاء الدعوات'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
