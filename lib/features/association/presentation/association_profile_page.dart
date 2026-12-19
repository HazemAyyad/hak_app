import 'association_labels.dart';
import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart'
    show workspaceError, workspaceConfirm;
import '../data/association_portal_repository.dart';
import 'association_attachment_page.dart';
import 'association_guard.dart';
import 'association_questions.dart';
import 'association_family_requests_page.dart';

class AssociationProfilePage extends StatefulWidget {
  const AssociationProfilePage({super.key, required this.session});
  final AppSession session;
  @override
  State<AssociationProfilePage> createState() => _AssociationProfilePageState();
}

class _AssociationProfilePageState extends State<AssociationProfilePage> {
  AssociationPortalRepository? _repository;
  Map<String, dynamic>? _data;
  final _answers = <String, dynamic>{};
  final _changed = <String>{};
  final _form = GlobalKey<FormState>();
  String? _error;
  bool _busy = false, _uploading = false;
  bool _allowPop = false, _restoredDraft = false;
  Timer? _draftTimer;
  late final owner = '${widget.session.profile?['id']}';
  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store = await AssociationStore.open(owner);
      if (!mounted) {
        await store.close();
        return;
      }
      _repository = AssociationPortalRepository(widget.session, store);
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _load() async {
    try {
      await _repository!.syncReceipts();
      final data = await _repository!.read('profile');
      final draft = await _repository!.store.cached('portal:profile:draft');
      if (mounted) {
        setState(() {
          _data = data;
          _answers
            ..clear()
            ..addAll(Map<String, dynamic>.from(data['record'] as Map));
          _changed.clear();
          if ((draft?['record'] as Map? ?? {}).isNotEmpty) {
            _answers.addAll(Map<String, dynamic>.from(draft!['record'] as Map));
            _changed.addAll((draft['record'] as Map).keys.cast<String>());
            _data = {...data, '_revision': draft['revision']};
            _restoredDraft = true;
          }
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<String?> _upload(String key) async {
    final file = await openFile();
    if (file == null) return null;
    return _repository!.upload(0, key, file, startPath: 'profile/transfers');
  }

  Future<void> _redeemCategoryCode() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          associationEnglishSelected(context)
              ? 'Category access code'
              : 'كود الانضمام لفئة',
        ),
        content: TextField(
          controller: controller,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          maxLength: 16,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const AssociationText('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().length == 16)
                Navigator.pop(ctx, controller.text.trim());
            },
            child: Text(
              associationEnglishSelected(context) ? 'Join' : 'انضمام',
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _repository!.command(
        'POST',
        'profile/category-code',
        {'code': code},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['queued'] == true
                ? associationText(context, 'حُفظ التعديل للمزامنة عند الاتصال.')
                : '${result['category']}',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || _uploading || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final input = {
        'record': {for (final key in _changed) key: _answers[key]},
        'expected_revision': _data!['_revision'],
      };
      final result = await _repository!.command('PUT', 'profile', input);
      _draftTimer?.cancel();
      await _repository!.store.cache('portal:profile:draft', {});
      if (!mounted) return;
      setState(() {
        _changed.clear();
        _restoredDraft = false;
      });
      if (result['queued'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: AssociationText('حُفظ التعديل للمزامنة عند الاتصال.'),
          ),
        );
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      } else {
        await _repository!.store.cache('portal:profile', result);
        await _load();
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    unawaited(_close());
    super.dispose();
  }

  Future<void> _persistDraft() async {
    if (_repository == null || _data == null) return;
    await _repository!.store.cache(
      'portal:profile:draft',
      _changed.isEmpty
          ? {}
          : {
              'revision': _data!['_revision'],
              'record': {for (final key in _changed) key: _answers[key]},
            },
    );
  }

  Future<void> _close() async {
    try {
      await _persistDraft();
    } catch (_) {
      /* The navigation guard keeps the page open if a requested save fails. */
    } finally {
      await _repository?.store.close();
    }
  }

  Future<void> _discard() async {
    if (!await workspaceConfirm(
      context,
      'إلغاء المسودة',
      'تجاهل تعديلاتي المحلية وإعادة تحميل الملف المحفوظ؟',
    )) {
      return;
    }
    _draftTimer?.cancel();
    await _repository!.store.cache('portal:profile:draft', {});
    if (mounted) {
      setState(() {
        _restoredDraft = false;
        _changed.clear();
        _error = null;
      });
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.session,
    account: owner,
    child: PopScope(
      canPop: _allowPop || (!_busy && !_uploading && _changed.isEmpty),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !mounted || _busy || _uploading) return;
        if (await workspaceConfirm(
              context,
              'تعديلات لم تُرسل',
              'مغادرة الملف مع حفظ تعديلاتي كمسودة على هذا الجهاز؟',
            ) &&
            mounted) {
          await _persistDraft();
          if (!mounted) return;
          setState(() => _allowPop = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const AssociationText('ملفي لدى الجمعية')),
        bottomNavigationBar: _data != null
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: _busy || _uploading || _changed.isEmpty
                        ? null
                        : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const AssociationText('حفظ تعديلاتي'),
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
              if (_data == null && _error == null)
                const Center(child: CircularProgressIndicator()),
              if (_data != null) ...[
                if (_restoredDraft)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: AssociationText(
                        'استُعيدت مسودة تعديلك من هذا الجهاز. إذا تغيّر الملف أو انتهى تفويض التصحيح، يطلب الحفظ مراجعة التغييرات.',
                      ),
                    ),
                  ),
                if (_changed.isNotEmpty)
                  TextButton(
                    onPressed: _busy || _uploading ? null : _discard,
                    child: const AssociationText(
                      'إلغاء المسودة وإعادة تحميل الملف',
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(
                          '${_data!['record']['full_name']}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'كود الملف: ${_data!['access_code'] ?? 'لم يُصدر بعد'}',
                        ),
                        const SizedBox(height: 16),
                        Container(
                          color: Colors.white,
                          child: QrImageView(
                            data: '${_data!['qr_payload']}',
                            size: MediaQuery.sizeOf(context).width < 360
                                ? 180
                                : 220,
                            semanticsLabel: 'رمز ملف المستفيد للحضور والتسليم',
                          ),
                        ),
                        const SizedBox(height: 12),
                        const AssociationText(
                          'اعرض الرمز للموظف المخوّل عند الحضور أو استلام المساعدة.',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const AssociationText(
                  'يمكنك تعديل العنوان وأرقام التواصل مباشرة. أي حقل إضافي يحتاج أن تفتحه الإدارة للتصحيح.',
                ),
                for (final category
                    in (_data!['categories'] as List? ?? [_data!['category']])
                        .whereType<String>())
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(category),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy || _uploading || _changed.isNotEmpty
                      ? null
                      : _redeemCategoryCode,
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: Text(
                    associationEnglishSelected(context)
                        ? 'Enter category code'
                        : 'إدخال كود فئة',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy || _uploading || _changed.isNotEmpty
                      ? null
                      : () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AssociationFamilyRequestsPage(
                                repository: _repository!,
                              ),
                            ),
                          );
                          if (mounted) await _load();
                        },
                  icon: const Icon(Icons.person_add_outlined),
                  label: Text(
                    associationEnglishSelected(context)
                        ? 'Family member requests'
                        : 'طلبات إضافة أفراد الأسرة',
                  ),
                ),
                if (_data!['family'] is List)
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.groups_outlined),
                      title: Text(
                        '${associationText(context, 'أفراد الأسرة')} (${_data!['family'].length})',
                      ),
                      children: [
                        for (final member in _data!['family'])
                          ListTile(
                            title: Text('${member['full_name']}'),
                            subtitle: Text('${member['relation'] ?? ''}'),
                          ),
                      ],
                    ),
                  ),
                if (_data!['_cached_at'] != null)
                  const AssociationText(
                    'تعرض نسخة محفوظة من ملفك. يعتمد الخادم التغييرات بعد الاتصال.',
                  ),
                const SizedBox(height: 20),
                AssociationQuestions(
                  key: ValueKey(_data!['_revision']),
                  fields: [
                    for (final raw in _data!['fields'] as List)
                      Map<String, dynamic>.from(raw as Map),
                  ],
                  answers: _answers,
                  enabled: !_busy,
                  editable: List<String>.from(
                    _data!['editable_fields'] as List,
                  ).toSet(),
                  onChanged: (key, value) => setState(() {
                    _answers[key] = value;
                    _changed.add(key);
                    _draftTimer?.cancel();
                    _draftTimer = Timer(
                      const Duration(milliseconds: 300),
                      () => unawaited(_persistDraft()),
                    );
                  }),
                  upload: _upload,
                  openAttachment: (value) =>
                      openAssociationAttachment(context, widget.session, value),
                  onBusy: (busy) => setState(() => _uploading = busy),
                  onError: (_) => setState(
                    () => _error =
                        'تعذّر رفع الصورة. اختر الملف نفسه لاستكمال الرفع.',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
