import 'association_labels.dart';
import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../account/data/app_session.dart';
import '../../account/presentation/account_sign_out_button.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import '../data/association_portal_repository.dart';
import 'association_questions.dart';
import 'association_guard.dart';
import 'association_attachment_page.dart';
import 'association_legacy_form_page.dart';
import 'association_sweet_alert.dart';
import '../../../app_loading.dart';

class AssociationPortalPage extends StatefulWidget {
  const AssociationPortalPage({
    super.key,
    required this.session,
    this.showRequests = false,
    this.showSignOut = true,
  });
  final AppSession session;
  final bool showRequests;
  final bool showSignOut;
  @override
  State<AssociationPortalPage> createState() => _AssociationPortalPageState();
}

class _AssociationPortalPageState extends State<AssociationPortalPage> {
  AssociationPortalRepository? _repository;
  Map<String, dynamic>? _data;
  List<dynamic> _legacyForms = [];
  String? _error;
  bool _loading = true;
  late bool _showRequests = widget.showRequests;
  bool _actionOnly = false;

  bool _requiresAction(dynamic status) =>
      status == 'correction_requested' || status == 'draft';

  bool _shows(dynamic status) =>
      (status != null) == _showRequests &&
      (!_showRequests || !_actionOnly || _requiresAction(status));
  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store = await AssociationStore.open(
        '${widget.session.profile?['id']}',
      );
      if (!mounted) {
        await store.close();
        return;
      }
      _repository = AssociationPortalRepository(widget.session, store);
      await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _repository!.read('forms');
      if (mounted) setState(() => _data = data);
      final legacy = await _repository!.read('legacy-forms');
      if (mounted)
        setState(() => _legacyForms = legacy['items'] as List? ?? []);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    final route = ModalRoute.of(context);
    await widget.session.logout();
    if (mounted && route?.isCurrent == true && widget.session.profile == null) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    unawaited(_repository?.store.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, widget.session.religious]),
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: AssociationText(_showRequests ? 'طلباتي' : 'خدمات الجمعية'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading || _repository == null ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar: !widget.showSignOut || widget.session.profile == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: AccountSignOutButton(
                onPressed: widget.session.busy || widget.session.religious.busy
                    ? null
                    : _signOut,
              ),
            ),
      body:
          !widget.session.verified ||
              _repository != null && !_repository!.current
          ? const Center(
              child: AssociationText('تحقق من تسجيل الدخول للوصول إلى ملفاتك.'),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: AssociationText('طلباتي'),
                    ),
                    ButtonSegment(
                      value: false,
                      label: AssociationText('خدمات الجمعية'),
                    ),
                  ],
                  selected: {_showRequests},
                  onSelectionChanged: (value) =>
                      setState(() => _showRequests = value.single),
                ),
                const SizedBox(height: 12),
                if (_showRequests)
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const AssociationText('الكل'),
                        selected: !_actionOnly,
                        onSelected: (_) => setState(() => _actionOnly = false),
                      ),
                      ChoiceChip(
                        label: const AssociationText('تحتاج إجراء'),
                        selected: _actionOnly,
                        onSelected: (_) => setState(() => _actionOnly = true),
                      ),
                    ],
                  ),
                if (_loading) const AppLoadingSkeleton(page: false, lines: 8),
                if (_error != null) Text(_error!),
                if (_data?['_cached_at'] != null)
                  const AssociationText(
                    'آخر بيانات محفوظة — يمكنك إكمال المسودة محليًا، ويحتاج الإرسال النهائي اتصالًا.',
                  ),
                if (!_loading &&
                    !(_data?['items'] as List? ?? []).any(
                      (form) => _shows(form['submission']?['status']),
                    ) &&
                    !_legacyForms.any((form) => _shows(form['status'])))
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: AssociationText(
                      _showRequests && _actionOnly
                          ? 'لا توجد طلبات تحتاج إجراء الآن.'
                          : _showRequests
                          ? 'لا توجد طلبات سابقة حاليًا.'
                          : 'لا توجد خدمات متاحة حاليًا.',
                    ),
                  ),
                for (final raw in (_data?['items'] as List? ?? []).where(
                  (form) => _shows(form['submission']?['status']),
                ))
                  Builder(
                    builder: (context) {
                      final form = Map<String, dynamic>.from(raw as Map);
                      final status = (form['submission'] as Map?)?['status'];
                      return Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.assignment_outlined,
                            size: 20,
                          ),
                          title: Text('${form['title']}'),
                          subtitle: Text(
                            status == null
                                ? form['accepting'] == true
                                      ? 'متاح للتقديم'
                                      : 'غير متاح للتقديم الآن'
                                : const {
                                        'draft': 'مسودة',
                                        'submitted': 'قيد المراجعة',
                                        'approved': 'مقبول',
                                        'rejected': 'مرفوض',
                                        'correction_requested':
                                            'يلزم تصحيح بعض الحقول',
                                        'archived': 'مؤرشف',
                                      }[status] ??
                                      '$status',
                          ),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => AssociationGuard(
                                  session: widget.session,
                                  account: _repository!.store.account,
                                  child: AssociationPortalFormPage(
                                    repository: _repository!,
                                    formId: form['id'] as int,
                                  ),
                                ),
                              ),
                            );
                            if (mounted) await _load();
                          },
                        ),
                      );
                    },
                  ),
                for (final raw in _legacyForms.where(
                  (form) => _shows(form['status']),
                ))
                  Builder(
                    builder: (context) {
                      final form = Map<String, dynamic>.from(raw as Map);
                      final title = associationEnglishSelected(context)
                          ? '${form['title_en']}'
                          : '${form['title']}';
                      final status = form['status'];
                      return Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.assignment_outlined,
                            size: 20,
                          ),
                          title: Text(title),
                          subtitle: AssociationText(
                            status == null
                                ? (form['accepting'] == true
                                      ? 'متاح للتقديم'
                                      : 'غير متاح للتقديم الآن')
                                : associationLegacyStatus(status),
                          ),
                          trailing: form['can_open'] == true
                              ? const Icon(Icons.chevron_left)
                              : null,
                          onTap: form['can_open'] != true
                              ? null
                              : () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => AssociationGuard(
                                        session: widget.session,
                                        account: _repository!.store.account,
                                        child: AssociationLegacyFormPage(
                                          repository: _repository!,
                                          form: '${form['key']}',
                                          title: title,
                                        ),
                                      ),
                                    ),
                                  );
                                  if (mounted) await _load();
                                },
                        ),
                      );
                    },
                  ),
              ],
            ),
    ),
  );
}

class AssociationPortalFormPage extends StatefulWidget {
  const AssociationPortalFormPage({
    super.key,
    required this.repository,
    required this.formId,
  });
  final AssociationPortalRepository repository;
  final int formId;
  @override
  State<AssociationPortalFormPage> createState() =>
      _AssociationPortalFormPageState();
}

class _AssociationPortalFormPageState extends State<AssociationPortalFormPage> {
  final _form = GlobalKey<FormState>();
  Map<String, dynamic>? _data, _pending;
  final _answers = <String, dynamic>{};
  String? _error;
  bool _loading = true, _busy = false, _uploading = false;
  Timer? _draftTimer;
  Future<void> _draftWrite = Future.value();
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await widget.repository.read('forms/${widget.formId}');
      final draft = await widget.repository.store.cached(
        'portal:draft:${widget.formId}',
      );
      final pending = await widget.repository.store.cached(
        'portal:final:${widget.formId}',
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _pending = pending;
        _answers
          ..clear()
          ..addAll(
            Map<String, dynamic>.from(
              (data['submission'] as Map?)?['answers'] as Map? ?? {},
            ),
          );
        final revision = (data['submission'] as Map?)?['_revision'];
        if (draft != null &&
            draft['base_revision'] == revision &&
            draft['form_revision'] == data['revision']) {
          _answers.addAll(Map<String, dynamic>.from(draft['answers'] as Map));
        }
        if (pending != null) {
          _answers.addAll(
            Map<String, dynamic>.from(pending['input']['answers'] as Map),
          );
        }
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _draft() {
    final answers = Map<String, dynamic>.from(_answers);
    final input = {
      'answers': answers,
      'base_revision': (_data?['submission'] as Map?)?['_revision'],
      'form_revision': _data?['revision'],
    };
    return _draftWrite = _draftWrite
        .catchError((Object _) {})
        .then(
          (_) => widget.repository.store.cache(
            'portal:draft:${widget.formId}',
            input,
          ),
        );
  }

  void _change(String key, dynamic value) {
    setState(() => _answers[key] = value);
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_draft());
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    if (_data != null && _pending == null) unawaited(_draft());
    super.dispose();
  }

  Future<String?> _upload(String key) async {
    final file = await openFile();
    if (file == null) return null;
    return widget.repository.upload(widget.formId, key, file);
  }

  Future<void> _submit(bool finalSubmission) async {
    if (_busy || _uploading || _data == null) return;
    if (finalSubmission &&
        _pending == null &&
        !_form.currentState!.validate()) {
      return;
    }
    if (finalSubmission &&
        _pending == null &&
        !await confirmAssociationAction(
          context,
          title: associationText(context, 'إرسال الطلب؟'),
          message: associationText(
            context,
            'راجع إجاباتك قبل الإرسال. لكل مستفيد طلب نهائي واحد لهذا النموذج.',
          ),
          confirmLabel: associationText(context, 'إرسال'),
          cancelLabel: associationText(context, 'مراجعة'),
          icon: Icons.send_outlined,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Map<String, dynamic>? location;
      final correction =
          (_data!['submission'] as Map?)?['status'] == 'correction_requested';
      if (_pending == null &&
          finalSubmission &&
          !correction &&
          (_data!['requires_location'] == true ||
              _data!['requires_location'] == 1)) {
        location = await associationDeviceLocation(context);
      }
      final editable = List<String>.from(
        (_data!['submission'] as Map?)?['editable_fields'] as List? ?? [],
      );
      final input = {
        'answers': correction
            ? {for (final key in editable) key: _answers[key]}
            : _answers,
        'final': finalSubmission,
        'form_revision': _data!['revision'],
        if (_data!['submission'] != null)
          'expected_revision': _data!['submission']['_revision'],
        'location': ?location,
      };
      await _draft();
      await widget.repository.send(widget.formId, input);
      if (!mounted) return;
      _draftTimer?.cancel();
      await showAssociationSweetAlert(
        context,
        true,
        associationEnglishSelected(context)
            ? (finalSubmission ? 'Your request was submitted.' : 'Draft saved.')
            : (finalSubmission ? 'تم إرسال الطلب.' : 'حُفظت المسودة.'),
      );
      if (!mounted) return;
      await _load();
    } catch (error) {
      final pending = await widget.repository.store.cached(
        'portal:final:${widget.formId}',
      );
      if (mounted) {
        setState(() {
          _error = workspaceError(error);
          _pending = pending;
        });
        await showAssociationSweetAlert(
          context,
          false,
          pending == null
              ? _error!
              : associationEnglishSelected(context)
              ? 'The server did not confirm receipt. Reopen this request to check its status.'
              : 'لم يصل تأكيد من الخادم. ارجع لهذا الطلب للتحقق من نتيجة الإرسال.',
          pending: pending != null,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final submission = _data?['submission'] as Map?;
    final correction = submission?['status'] == 'correction_requested';
    final correctionFields = correction
        ? (submission?['editable_fields'] as List? ?? [])
              .map((key) => '$key')
              .toSet()
        : <String>{};
    final fields = [
      for (final raw in _data?['fields'] as List? ?? [])
        Map<String, dynamic>.from(raw as Map),
    ];
    final editable =
        _data != null &&
        _pending == null &&
        (correction ||
            submission?['submitted_at'] == null && _data!['accepting'] == true);
    return Scaffold(
      appBar: AppBar(title: Text('${_data?['title'] ?? 'نموذج خدمة'}')),
      bottomNavigationBar: editable || _pending != null
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _pending != null
                    ? FilledButton(
                        onPressed: _busy ? null : () => _submit(true),
                        child: const AssociationText('تحقق من الإرسال السابق'),
                      )
                    : OverflowBar(
                        spacing: 12,
                        overflowSpacing: 8,
                        alignment: MainAxisAlignment.spaceBetween,
                        children: [
                          OutlinedButton(
                            onPressed: _busy || _uploading
                                ? null
                                : () => _submit(false),
                            child: const AssociationText('حفظ مسودة'),
                          ),
                          FilledButton(
                            onPressed: _busy || _uploading
                                ? null
                                : () => _submit(true),
                            child: AssociationText(
                              correction ? 'إعادة إرسال الطلب' : 'إرسال الطلب',
                            ),
                          ),
                        ],
                      ),
              ),
            )
          : null,
      body: _loading
          ? const AppLoadingSkeleton(lines: 8)
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_pending != null)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: AssociationText(
                          'لم يصل تأكيد الإرسال السابق. تحقّق من نتيجته قبل تعديل الطلب أو إرساله مجددًا.',
                        ),
                      ),
                    ),
                  if (_data != null) ...[
                    if (submission != null)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            correction
                                ? Icons.edit_note
                                : Icons.assignment_outlined,
                          ),
                          title: AssociationText(
                            correction
                                ? 'يلزم تصحيح بعض الحقول'
                                : switch (submission['status']) {
                                    'draft' => 'مسودة',
                                    'submitted' => 'قيد المراجعة',
                                    'archived' => 'مؤرشف',
                                    _ => associationLegacyStatus(
                                      submission['status'],
                                    ),
                                  },
                          ),
                          subtitle: correction
                              ? const AssociationText(
                                  'عدّل الحقول المحددة ثم أعد إرسال الطلب.',
                                )
                              : null,
                        ),
                      ),
                    if ('${_data!['description'] ?? ''}'.trim().isNotEmpty)
                      Text('${_data!['description']}'),
                    if (_data!['requires_location'] == true ||
                        _data!['requires_location'] == 1)
                      const AssociationText(
                        'الموقع الجغرافي مطلوب عند الإرسال النهائي. سيطلب التطبيق إذنك لتحديد موقع الإرسال.',
                      ),
                    if (submission?['reason'] != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'رسالة الإدارة: ${submission!['reason']}',
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    AssociationQuestions(
                      key: ValueKey('${submission?['_revision']}:$_loading'),
                      fields: correction
                          ? fields
                                .where(
                                  (field) =>
                                      correctionFields.contains(field['key']),
                                )
                                .toList()
                          : fields,
                      answers: _answers,
                      enabled: editable && !_busy,
                      editable: correction ? correctionFields : null,
                      onChanged: _change,
                      upload: _upload,
                      openAttachment: (value) => openAssociationAttachment(
                        context,
                        widget.repository.session,
                        value,
                      ),
                      onBusy: (value) => setState(() => _uploading = value),
                      onError: (error) => setState(
                        () => _error =
                            'تعذّر إتمام المرفق أو تحديد الموقع. اختر الملف نفسه لاستكمال الرفع، أو تحقق من إذن الموقع.',
                      ),
                    ),
                    if (_busy)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(8),
                          child: SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
