import '../../association/presentation/association_searchable_select.dart';
import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../../core/localization/locale_formats.dart';
import '../../../core/localization/time_picker_12h.dart';
import '../../account/data/app_session.dart';
import 'admin_page.dart';
import 'admin_media_preview.dart';
import 'admin_audio_import_page.dart';
import 'admin_workspace_home.dart';
import 'association_workspace.dart';
import 'admin_quran_reference_page.dart';
import 'admin_account_directory.dart';
import '../../association/presentation/association_labels.dart';

const workspaceSections = <String, (String, IconData, String)>{
  'messages': ('رسائل حق', Icons.mail_outline, 'publications.manage'),
  'stories': ('قصص حق', Icons.auto_stories_outlined, 'publications.manage'),
  'schedule': (
    'جدول النشر',
    Icons.calendar_month_outlined,
    'publications.manage',
  ),
  'daily': ('محتوى الرئيسية', Icons.today_outlined, 'catalogs.manage'),
  'articles': ('مقالات ومعلومات', Icons.article_outlined, 'catalogs.manage'),
  'tafsirs': ('مصادر التفسير', Icons.auto_stories_outlined, 'catalogs.manage'),
  'push': ('إشعارات الرسائل', Icons.notifications_outlined, 'services.manage'),
  'circles': ('حلقات الذكر', Icons.groups_outlined, 'community.manage'),
  'entries': (
    'ادعُ معي والتعليقات',
    Icons.forum_outlined,
    'community.moderate',
  ),
  'reports': ('البلاغات', Icons.flag_outlined, 'community.moderate'),
  'library': (
    'الأدعية والسنن والأحاديث والرقية',
    Icons.menu_book_outlined,
    'library.manage',
  ),
  'categories': (
    'التصنيفات وترتيبها',
    Icons.category_outlined,
    'library.manage',
  ),
  'adhkar-items': ('أذكار المسلم', Icons.eco_outlined, 'catalogs.manage'),
  'adhkar-groups': (
    'مجموعات الأذكار وترتيبها',
    Icons.format_list_bulleted,
    'catalogs.manage',
  ),
  'sakinah': ('محتوى سكينة', Icons.air_outlined, 'catalogs.manage'),
  'moods': ('بماذا تشعر؟', Icons.favorite_border, 'library.manage'),
  'ramadan': ('محتوى أيام رمضان', Icons.nightlight_outlined, 'library.manage'),
  'audio': ('المكتبة الصوتية', Icons.headphones_outlined, 'catalogs.manage'),
  'quran-reciters': (
    'قائمة قرّاء المصحف',
    Icons.record_voice_over_outlined,
    'catalogs.manage',
  ),
  'smart-reminders': (
    'محتوى التنبيهات الذكية',
    Icons.notifications_active_outlined,
    'catalogs.manage',
  ),
  'calendar-policy': (
    'التاريخ الهجري ومواقيت الصلاة',
    Icons.calendar_month_outlined,
    'catalogs.manage',
  ),
  'assistant': (
    'استخدام المساعد والميزانية',
    Icons.auto_awesome_outlined,
    'services.manage',
  ),
  'service-settings': (
    'حدود استخدام المساعد',
    Icons.tune_outlined,
    'services.manage',
  ),
  'subscriptions': (
    'باكج حق والاشتراكات',
    Icons.workspace_premium_outlined,
    'services.manage',
  ),
  'health': ('حالة الخدمات', Icons.monitor_heart_outlined, 'services.manage'),
  'accounts': ('حسابات التطبيق', Icons.person_outline, 'accounts.manage'),
};

String workspaceError(Object error) {
  if (error is DioException) {
    final response = error.response;
    if (response?.statusCode == 409) {
      return 'تغيّر السجل أثناء التعديل. حدّث القائمة وافتح أحدث نسخة.';
    }
    if (response?.statusCode == 404) {
      return 'هذا القسم يحتاج تحديث الخادم إلى إصدار لوحة الإدارة الجديد.';
    }
    if (response?.statusCode == 503) {
      return 'خدمة هذا القسم غير مهيأة على الخادم بعد.';
    }
    if ([401, 403].contains(response?.statusCode)) {
      return 'انتهت الجلسة أو لا تملك صلاحية هذا الإجراء.';
    }
    final body = response?.data;
    if (body is Map && response?.statusCode == 422) {
      final errors = body['errors'];
      if (errors is Map) {
        return errors.values.expand((v) => v is List ? v : [v]).join('\n');
      }
      if (body['message'] is String) return body['message'] as String;
    }
  }
  return 'تعذّر إتمام الطلب. تحقق من الاتصال وأعد المحاولة.';
}

Future<bool> workspaceConfirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    ) ??
    false;

class AdminWorkspacePage extends StatelessWidget {
  const AdminWorkspacePage({super.key, required this.session});
  final AppSession session;

  void _push(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  void _open(BuildContext context, String section, {bool create = false}) =>
      _push(
        context,
        AdminWorkspaceSection(
          session: session,
          section: section,
          createOnOpen: create,
        ),
      );

  bool _allowed(String key) {
    final permission = workspaceSections[key]!.$3;
    return (session.profile?['locales'] as List? ?? []).isEmpty &&
        (session.can(permission) ||
            permission == 'catalogs.manage' &&
                (session.can('catalogs.review') ||
                    session.can('catalogs.publish')));
  }

  @override
  Widget build(BuildContext context) => AdminSessionBoundary(
    session: session,
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final links = <AdminWorkspaceLink>[];
        const descriptions = {
          'messages': 'الرسائل والمسودات وحالة النشر',
          'stories': 'القصص والوسائط ومواعيد عرضها',
          'schedule': 'المنشورات القادمة ومواعيد نشرها',
          'daily': 'اختيار آية اليوم ومحتوى الرئيسية',
          'articles': 'المقالات والمعلومات والغلاف وترتيب ظهورها في الرئيسية',
          'library': 'المواد الأصلية والنصوص والمراجع',
          'categories': 'تصنيف مواد المكتبة وترتيب عرضها',
          'adhkar-items': 'نصوص الأذكار والتكرار والمصادر',
          'adhkar-groups': 'تنظيم الأذكار داخل مجموعاتها',
          'sakinah': 'مسارات السكينة والأذكار المرتبطة بها',
          'moods': 'المواد المقترحة لكل حالة شعورية',
          'ramadan': 'المواد المرتبطة بأيام رمضان',
          'audio': 'القراء والتلاوات وأصوات الأذان والتذكير',
          'tafsirs': 'إتاحة مصادر التفسير وأسماؤها',
          'circles': 'الحلقات والأهداف ومساهمات المشاركين',
          'entries': 'مراجعة المشاركات والتعليقات',
          'reports': 'متابعة البلاغات واتخاذ الإجراء المناسب',
          'assistant': 'الاستهلاك الشهري ومتابعة الميزانية',
          'service-settings': 'حصص الاستخدام وسقف الميزانية',
          'subscriptions': 'حالة الاشتراكات وتواريخ انتهائها',
          'health': 'جاهزية خدمات التطبيق',
          'push': 'حالات الإرسال ومحاولات التنفيذ',
          'accounts': 'الحسابات وحالة الوصول للمجتمع',
        };
        void group(
          AdminWorkspaceArea area,
          String title,
          String subtitle,
          List<String> keys,
        ) {
          for (final key in keys.where(_allowed)) {
            final section = workspaceSections[key]!;
            final createLabel = switch (key) {
              'messages' => 'رسالة جديدة',
              'stories' => 'قصة جديدة',
              'articles' => 'مقال جديد',
              _ => null,
            };
            links.add(
              AdminWorkspaceLink(
                id: key,
                title: section.$1,
                subtitle: descriptions[key] ?? subtitle,
                group: title,
                icon: section.$2,
                area: area,
                onTap: () => _open(context, key),
                onCreate: createLabel == null
                    ? null
                    : () => _open(context, key, create: true),
                createLabel: createLabel,
              ),
            );
          }
        }

        group(
          AdminWorkspaceArea.content,
          'رسائل وقصص حق',
          'المنشورات والجدولة ومحتوى الرئيسية',
          ['messages', 'stories', 'schedule', 'daily', 'articles'],
        );
        group(
          AdminWorkspaceArea.content,
          'المكتبة الدينية',
          'النصوص والمصادر والأذكار وسكينة والصوتيات',
          [
            'library',
            'categories',
            'adhkar-items',
            'adhkar-groups',
            'sakinah',
            'moods',
            'ramadan',
            'audio',
            'tafsirs',
            'smart-reminders',
            'calendar-policy',
          ],
        );
        if (_allowed('tafsirs') || _allowed('audio'))
          links.add(
            AdminWorkspaceLink(
              id: 'quran-reference',
              title: 'السور والآيات',
              subtitle: 'تصفح مرجع القرآن والبحث في ١١٤ سورة و٦٢٣٦ آية',
              group: 'القرآن الكريم',
              icon: Icons.menu_book_outlined,
              area: AdminWorkspaceArea.content,
              space: 'application',
              homeModule: 'quran',
              onTap: () => _push(context, const AdminQuranReferencePage()),
            ),
          );
        if (_allowed('tafsirs')) {
          links.add(
            AdminWorkspaceLink(
              id: 'quran-tafsirs',
              title: 'مصادر التفسير',
              subtitle: 'أسماء المصادر وإتاحتها',
              group: 'القرآن الكريم',
              icon: Icons.auto_stories_outlined,
              area: AdminWorkspaceArea.content,
              space: 'application',
              homeModule: 'quran',
              onTap: () => _open(context, 'tafsirs'),
            ),
          );
        }
        if (_allowed('quran-reciters')) {
          links.add(
            AdminWorkspaceLink(
              id: 'quran-reciters',
              title: 'قائمة قرّاء المصحف',
              subtitle: 'إظهار القراء المدمجين وإخفاؤهم وترتيبهم',
              group: 'القرآن الكريم',
              icon: Icons.headphones_outlined,
              area: AdminWorkspaceArea.content,
              space: 'application',
              homeModule: 'quran',
              onTap: () => _open(context, 'quran-reciters'),
            ),
          );
        }
        if (canAccessLanguageWorkspace(session))
          links.add(
            AdminWorkspaceLink(
              id: 'languages',
              title: 'اللغات والترجمات ومصادر القرآن والأحاديث',
              subtitle: 'مراجعة ونشر إصدارات اللغة والمصادر',
              group: 'اللغات ومصادر المحتوى',
              icon: Icons.translate,
              area: AdminWorkspaceArea.content,
              onTap: () => _push(context, AdminLanguagesPage(session: session)),
            ),
          );
        group(
          AdminWorkspaceArea.community,
          'مجتمع حق',
          'الحلقات ومراجعة المشاركات والتعليقات والبلاغات',
          ['circles', 'entries', 'reports'],
        );
        group(
          AdminWorkspaceArea.management,
          'خدمات التطبيق',
          'الاستخدام والاشتراكات وجاهزية الخدمات',
          ['assistant', 'service-settings', 'subscriptions', 'health', 'push'],
        );
        group(
          AdminWorkspaceArea.management,
          'حسابات التطبيق',
          'حالة الحساب ووصوله للمجتمع',
          ['accounts'],
        );
        if (session.can('team.manage')) {
          for (final audit in [false, true]) {
            links.add(
              AdminWorkspaceLink(
                id: audit ? 'audit' : 'team',
                title: audit ? 'سجل العمليات' : 'فريق الإدارة والصلاحيات',
                subtitle: audit
                    ? 'متابعة إجراءات فريق الإدارة'
                    : 'الأعضاء ونطاق الوصول',
                group: 'الفريق والصلاحيات',
                icon: audit
                    ? Icons.history
                    : Icons.admin_panel_settings_outlined,
                area: AdminWorkspaceArea.management,
                onTap: () => _push(
                  context,
                  AdminTeamPage(session: session, audit: audit),
                ),
              ),
            );
          }
        }
        if (canManageAppSettings(session)) {
          links.add(
            AdminWorkspaceLink(
              id: 'settings',
              title: 'الإعدادات العامة',
              subtitle: 'إعدادات عرض المصادر والحواشي',
              group: 'إعدادات التطبيق',
              icon: Icons.settings_outlined,
              area: AdminWorkspaceArea.management,
              onTap: () =>
                  _push(context, AdminAppSettingsPage(session: session)),
            ),
          );
        }
        return AssociationWorkspace(session: session, links: links);
      },
    ),
  );
}

class AdminWorkspaceSection extends StatefulWidget {
  const AdminWorkspaceSection({
    super.key,
    required this.session,
    required this.section,
    this.createOnOpen = false,
  });
  final AppSession session;
  final String section;
  final bool createOnOpen;
  @override
  State<AdminWorkspaceSection> createState() => _AdminWorkspaceSectionState();
}

class _AdminWorkspaceSectionState extends State<AdminWorkspaceSection> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true, _busy = false, _opened = false;
  int _page = 1, _generation = 0;
  String _query = '', _status = '';
  String _accountType = '', _participation = '';
  Timer? _debounce;
  String get section => widget.section;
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
      final data = await widget.session.adminRequest(
        'GET',
        'workspace/$section?page=$_page&q=${Uri.encodeQueryComponent(_query)}&status=$_status'
            '${section == 'accounts' ? '&type=$_accountType&participation=$_participation' : ''}',
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = data;
        _loading = false;
      });
      if (widget.createOnOpen && !_opened && data['can_create'] == true) {
        _opened = true;
        await _edit({});
      }
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _error = workspaceError(e);
        });
      }
    }
  }

  Future<void> _edit(Map<String, dynamic> record) async {
    if (['messages', 'stories', 'schedule'].contains(section) &&
        record.isNotEmpty &&
        record['status'] != 'draft' &&
        !widget.session.can('publications.publish')) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${record['title']}'),
          content: const Text(
            'تحرير هذا المنشور يحتاج صلاحية نشر رسائل وقصص حق.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      );
      return;
    }
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => AdminWorkspaceEditor(
          session: widget.session,
          section: section == 'schedule'
              ? (record['channel'] == 'story' ? 'stories' : 'messages')
              : section,
          record: record,
          metadata: _data!,
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _action(Map row, String action, String label) async {
    if (_busy ||
        !await workspaceConfirm(
          context,
          label,
          action == 'publish'
              ? 'سيُنشر الإصدار المراجَع للأذكار وسكينة وبطاقات الرئيسية والمقالات والتسجيلات معًا. يصل بعد تحديث محتوى التطبيق.'
              : action == 'review'
              ? 'راجع جميع مسودات الأذكار وسكينة وبطاقات الرئيسية والمقالات والتسجيلات؛ الاعتماد يشمل الإصدار كاملًا.'
              : action == 'publish_record'
              ? 'ستُنشر هذه المادة وحدها بعد مراجعتها، وتبقى مسودات المواد الأخرى محفوظة.'
              : action == 'review_record'
              ? 'اعتماد النص والمصدر والإعدادات الحالية لهذه المادة وحدها بعد مراجعتها؟'
              : 'تأكيد الإجراء على السجل المختار؟',
        )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.session.adminRequest(
        'POST',
        'workspace/$section/${row['id'] ?? 'catalog'}/action',
        data: {'action': action, 'revision': _data!['revision']},
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$label: تم بنجاح')));
        await _load();
      }
    } catch (e) {
      if (mounted) setState(() => _error = workspaceError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _label(Map row) =>
      '${row['title'] ?? row['name'] ?? row['body'] ?? row['reason'] ?? row['month'] ?? row['id'] ?? row['day'] ?? ''}';
  String _summary(Map row) {
    if (section == 'articles') {
      return [
        row['category'],
        row['published'] == true ? 'ظاهر' : 'مخفي',
        if (row['is_demo'] == true) 'محتوى تجريبي',
        row['summary'],
      ].whereType<String>().join(' · ');
    }
    if (section == 'circles') {
      return 'الهدف: ${row['goal']} · المساهمات: ${row['contributions']} · المشاركون: ${row['participants']}';
    }
    if (section == 'reports') {
      return '${row['target_type'] == 'entry' ? 'مشاركة' : 'حساب'} ${row['target_id']} · ${_statusLabel(row['status'])}';
    }
    if (section == 'assistant') {
      return 'المصروف: ${((row['spent'] as num) / 1000000).toStringAsFixed(4)} دولار · المحجوز: ${((row['reserved'] as num) / 1000000).toStringAsFixed(4)} دولار · ${row['halted'] == 1 || row['halted'] == true ? 'متوقف عند الحد' : 'ضمن الحد'}';
    }
    if (section == 'accounts') {
      return 'حساب ${row['id']} · ${row['active'] == false || row['active'] == 0 ? 'غير مفعّل' : 'مفعّل'} · ${row['suspended'] == true ? 'المشاركة موقوفة' : 'المشاركة متاحة'}';
    }
    if (section == 'push') {
      return 'منشور ${row['publication_id']} · ${_statusLabel(row['status'])} · المحاولات ${row['attempts']}';
    }
    if (section == 'subscriptions') {
      return 'حساب ${row['account_id']} · ${row['platform']} · ${row['state']} · حتى ${row['expires_at'] ?? '—'}';
    }
    if (section == 'service-settings') {
      return 'اليومي: ${row['daily_limit']} · الشهري: ${row['monthly_limit']}';
    }
    return [
      if (row['date'] != null) row['date'],
      if (row['status'] != null) _statusLabel(row['status']),
      if (row['publish_at'] != null) 'النشر: ${row['publish_at']}',
      if (row['expires_at'] != null) 'الانتهاء: ${row['expires_at']}',
      if (row['source'] != null) row['source'],
    ].join(' · ');
  }

  String _statusLabel(Object? status) =>
      const {
        'draft': 'مسودة',
        'scheduled': 'مجدول',
        'published': 'منشور',
        'hidden': 'مخفي',
        'pending': 'بانتظار',
        'approved': 'معتمد',
        'rejected': 'مرفوض',
        'deleted': 'محذوف',
        'open': 'مفتوح',
        'resolved': 'معالج',
        'sent': 'قبله المزود',
        'failed': 'فشل',
        'uncertain': 'غير مؤكد',
        'sending': 'جارٍ الإرسال',
        'skipped': 'متجاوز',
      }[status] ??
      '$status';

  Future<void> _detail(Map<String, dynamic> row) async {
    if ((_data!['fields'] as List).isNotEmpty) {
      await _edit(row);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => AdminSessionBoundary(
        session: widget.session,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_label(row), style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                if (section == 'accounts')
                  AccountDirectoryDetails(row: row)
                else
                  SelectableText(_summary(row)),
                if (row['parent_body'] != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('المشاركة الأصلية:\n${row['parent_body']}'),
                  ),
                if (row['target_body'] != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'المشاركة المبلّغ عنها:\n${row['target_body']}',
                    ),
                  ),
                for (final action
                    in (section == 'entries' && row['status'] != 'deleted'
                        ? [
                            ('approved', 'اعتماد المشاركة'),
                            ('rejected', 'رفض المشاركة'),
                          ]
                        : section == 'reports'
                        ? [
                            ('resolve', 'إغلاق البلاغ'),
                            if (row['target_type'] == 'entry')
                              ('hide', 'إخفاء المشاركة'),
                            ('suspend', 'إيقاف مشاركة الحساب'),
                            ('restore', 'استعادة المشاركة'),
                          ]
                        : section == 'accounts' &&
                              row['religious_account_id'] != null &&
                              widget.session.can('community.moderate')
                        ? [
                            if (row['suspended'] == true)
                              ('restore', 'استعادة المشاركة')
                            else
                              ('suspend', 'إيقاف المشاركة المجتمعية'),
                          ]
                        : <(String, String)>[]))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              unawaited(_action(row, action.$1, action.$2));
                            },
                      child: AssociationText(action.$2),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AdminSessionBoundary(
    session: widget.session,
    child: Scaffold(
      appBar: AppBar(
        title: AssociationText(workspaceSections[section]!.$1),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: _data?['can_create'] == true
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : () => _edit({}),
              label: const Text('إضافة'),
              icon: const Icon(Icons.add),
            )
          : null,
      body: Column(
        children: [
          if (![
            'health',
            'assistant',
            'subscriptions',
            'service-settings',
            'push',
          ].contains(section))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                decoration: InputDecoration(
                  labelText: associationText(
                    context,
                    section == 'accounts'
                        ? 'ابحث بالاسم أو البريد أو الهاتف أو رقم الحساب'
                        : 'البحث في هذا القسم',
                  ),
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) {
                  _debounce?.cancel();
                  _generation++;
                  _query = value;
                  _debounce = Timer(const Duration(milliseconds: 350), () {
                    _page = 1;
                    unawaited(_load());
                  });
                },
              ),
            ),
          if (['messages', 'stories', 'entries', 'reports'].contains(section))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AssociationSearchableSelect<String>(
                initialValue: '',
                decoration: const InputDecoration(labelText: 'حالة السجل'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('كل الحالات')),
                  for (final status
                      in section == 'reports'
                          ? ['open', 'resolved']
                          : section == 'entries'
                          ? ['pending', 'approved', 'rejected']
                          : ['draft', 'scheduled', 'published', 'hidden'])
                    DropdownMenuItem(
                      value: status,
                      child: Text(_statusLabel(status)),
                    ),
                ],
                onChanged: (value) {
                  _status = value ?? '';
                  _page = 1;
                  unawaited(_load());
                },
              ),
            ),
          if (_loading || _busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                if (section == 'accounts') ...[
                  AccountDirectoryFilters(
                    type: _accountType,
                    status: _status,
                    participation: _participation,
                    onChanged: (filter, value) {
                      _debounce?.cancel();
                      _query = _query.trim();
                      setState(() {
                        if (filter == 'type') _accountType = value;
                        if (filter == 'status') _status = value;
                        if (filter == 'participation') _participation = value;
                        _page = 1;
                      });
                      unawaited(_load());
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_data != null) AccountDirectoryOverview(data: _data!),
                  const SizedBox(height: 12),
                ],
                if (_data?['notice'] != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text('${_data!['notice']}'),
                  ),
                if (_data?['managed'] == true)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _data!['reviewed'] == true
                                ? 'إصدار المحتوى مراجَع وجاهز للنشر'
                                : 'مسودات محتوى عام تحتاج مراجعة',
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'يشمل الإصدار الأذكار وسكينة وبطاقات الرئيسية والتسجيلات. الحفظ لا ينشر المسودة.',
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (widget.session.can('catalogs.review'))
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _action(
                                          {},
                                          'review',
                                          'اعتماد الإصدار',
                                        ),
                                  child: const Text('اعتماد بعد المراجعة'),
                                ),
                              if (widget.session.can('catalogs.publish'))
                                FilledButton(
                                  onPressed: _busy || _data!['reviewed'] != true
                                      ? null
                                      : () => _action(
                                          {},
                                          'publish',
                                          'نشر الإصدار',
                                        ),
                                  child: const Text('نشر المحتوى المراجَع'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (!_loading &&
                    _data != null &&
                    (_data!['items'] as List).isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('لا توجد سجلات مطابقة.'),
                  ),
                for (final raw in _data?['items'] as List? ?? [])
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          title: Text(
                            _label(Map<String, dynamic>.from(raw as Map)),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: section == 'accounts'
                              ? AccountDirectorySummary(row: raw)
                              : Text(_summary(raw)),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: _busy || _loading
                              ? null
                              : () => _detail(Map<String, dynamic>.from(raw)),
                        ),
                        if (_data?['managed'] == true)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  raw['_has_unpublished_changes'] == false
                                      ? 'مطابقة للنسخة المنشورة'
                                      : 'تعديلات لم تُنشر بعد',
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (widget.session.can('catalogs.review'))
                                      TextButton(
                                        onPressed:
                                            _busy || raw['_reviewed'] == true
                                            ? null
                                            : () => _action(
                                                raw,
                                                'review_record',
                                                'اعتماد هذه المادة',
                                              ),
                                        child: const Text('اعتماد المادة'),
                                      ),
                                    if (widget.session.can('catalogs.publish'))
                                      TextButton(
                                        onPressed:
                                            _busy ||
                                                raw['_reviewed'] != true ||
                                                raw['_has_unpublished_changes'] ==
                                                    false
                                            ? null
                                            : () => _action(
                                                raw,
                                                'publish_record',
                                                'نشر هذه المادة',
                                              ),
                                        child: const Text('نشر المادة وحدها'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_page > 1 || _data?['has_more'] == true)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: _page > 1 && !_busy && !_loading
                            ? () {
                                _page--;
                                unawaited(_load());
                              }
                            : null,
                        child: const Text('السابق'),
                      ),
                      Text('$_page'),
                      TextButton(
                        onPressed:
                            _data?['has_more'] == true && !_busy && !_loading
                            ? () {
                                _page++;
                                unawaited(_load());
                              }
                            : null,
                        child: const Text('التالي'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class AdminWorkspaceEditor extends StatefulWidget {
  const AdminWorkspaceEditor({
    super.key,
    required this.session,
    required this.section,
    required this.record,
    required this.metadata,
  });
  final AppSession session;
  final String section;
  final Map<String, dynamic> record, metadata;
  @override
  State<AdminWorkspaceEditor> createState() => _AdminWorkspaceEditorState();
}

class _AdminWorkspaceEditorState extends State<AdminWorkspaceEditor> {
  int _audioImportRevision = 0;
  Future<void> _importAudio() async {
    final values = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => AdminAudioImportPage(
          session: widget.session,
          initialType: _values['type'] as String?,
        ),
      ),
    );
    if (!mounted || values == null) return;
    setState(() {
      _values.addAll(values);
      _audioImportRevision++;
      for (final entry in values.entries) {
        final controller = _controllers[entry.key];
        if (controller != null && entry.value is String) {
          controller.text = entry.value as String;
        }
      }
      _dirty = true;
    });
  }

  Widget _readOnlyField(Map<String, dynamic> field) {
    if (field['type'] == 'id' || field['type'] == 'media') {
      return const SizedBox.shrink();
    }
    final value = _values[field['key']];
    String text;
    if (field['type'] == 'bool') {
      text = value == true || value == 1 ? 'مفعّل' : 'غير مفعّل';
    } else if (value is List) {
      final options = field['options'] as List? ?? [];
      text = value
          .map(
            (entry) => entry is Map
                ? entry.values.join('\n')
                : options
                          .whereType<Map>()
                          .where((o) => o['value'] == '$entry')
                          .firstOrNull?['label'] ??
                      '$entry',
          )
          .join('\n');
    } else {
      text = '${value ?? '—'}';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${field['label']}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        SelectableText(text),
      ],
    );
  }

  String _dateLabel(Object? value, {bool dateOnly = false}) {
    final parsed = DateTime.tryParse('$value');
    if (parsed == null) return '';
    final local = parsed.toLocal();
    final formats = LocaleFormats(Localizations.localeOf(context).languageCode);
    return dateOnly
        ? formats.gregorianDate(local)
        : formats.gregorianDateTime(local);
  }

  late final Map<String, dynamic> _values = Map<String, dynamic>.from(
    jsonDecode(jsonEncode(widget.record)) as Map,
  );
  final Map<String, TextEditingController> _controllers = {};
  XFile? _media;
  bool _busy = false, _dirty = false;
  String? _error;
  List<Map<String, dynamic>> get fields =>
      List<Map<String, dynamic>>.from(widget.metadata['fields'] as List);
  @override
  void initState() {
    super.initState();
    if (_values['id'] == null && fields.any((f) => f['type'] == 'id')) {
      _values['id'] = 'custom-${DateTime.now().microsecondsSinceEpoch}';
    }
    if (widget.section == 'articles' && widget.record.isEmpty) {
      _values.addAll({
        'kind': 'article',
        'image': 'mosque',
        'author': 'فريق حق',
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _choose(
    Map<String, dynamic> field,
    Map<String, dynamic> values,
  ) async {
    final key = field['key'] as String;
    final selected = (values[key] as List? ?? []).map((v) => '$v').toList();
    String query = '';
    final options = List<Map<String, dynamic>>.from(
      field['options'] as List? ?? [],
    );
    final ordered = key == 'item_ids';
    List<Map<String, dynamic>> visibleOptions() {
      final filtered = options.where(
        (option) =>
            '${option['label']}'.toLowerCase().contains(query.toLowerCase()),
      );
      if (!ordered) return filtered.toList();
      final byId = {for (final option in filtered) option['value']: option};
      return [
        for (final id in selected)
          if (byId[id] case final row?) row,
        ...filtered.where((option) => !selected.contains(option['value'])),
      ];
    }

    void move(String id, int delta) {
      final index = selected.indexOf(id);
      if (index < 0 || index + delta < 0 || index + delta >= selected.length)
        return;
      selected.removeAt(index);
      selected.insert(index + delta, id);
    }

    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text('${field['label']}'),
          content: SizedBox(
            width: 400,
            height: 400,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'بحث'),
                  onChanged: (text) => update(() => query = text),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final option in visibleOptions())
                        ListTile(
                          title: Text(associationFieldLabel(context, option)),
                          subtitle: selected.contains(option['value'])
                              ? Text(
                                  'الترتيب: ${selected.indexOf(option['value'] as String) + 1}',
                                )
                              : null,
                          leading: Checkbox(
                            value: selected.contains(option['value']),
                            onChanged: (checked) => update(() {
                              if (checked == true) {
                                selected.add(option['value'] as String);
                              } else {
                                selected.remove(option['value']);
                              }
                            }),
                          ),
                          trailing:
                              ordered && selected.contains(option['value'])
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final delta in [-1, 1])
                                      IconButton(
                                        tooltip: delta == -1
                                            ? 'تقديم'
                                            : 'تأخير',
                                        onPressed: () => update(
                                          () => move(
                                            option['value'] as String,
                                            delta,
                                          ),
                                        ),
                                        icon: Icon(
                                          delta == -1
                                              ? Icons.arrow_upward
                                              : Icons.arrow_downward,
                                        ),
                                      ),
                                  ],
                                )
                              : null,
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
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, selected),
              child: const Text('اختيار'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        values[key] = result;
        _dirty = true;
      });
    }
  }

  Widget _field(
    Map<String, dynamic> field,
    Map<String, dynamic> values, {
    String prefix = '',
  }) {
    final key = field['key'] as String,
        type = field['type'] as String,
        label = associationFieldLabel(context, field);
    final controllerKey = '$prefix$key';
    final publication = ['messages', 'stories'].contains(widget.section);
    final religious = [
      'quran',
      'hadith',
      'dua',
      'dhikr',
      'tasbih',
    ].contains(_values['kind']);
    if (publication &&
        ((key == 'content_id' && !religious) ||
            (key == 'body' && religious) ||
            (key == 'youtube_id' && _values['kind'] != 'video') ||
            (key == 'link' && _values['kind'] != 'link'))) {
      return const SizedBox.shrink();
    }
    if (type == 'id') return const SizedBox.shrink();
    if (type == 'bool') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: values[key] == true || values[key] == 1,
        onChanged: _busy
            ? null
            : (v) => setState(() {
                values[key] = v;
                _dirty = true;
              }),
      );
    }
    if (type == 'multi') {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(
          'المختار: ${(values[key] as List? ?? []).length} · يُحفظ ترتيب الاختيار',
        ),
        trailing: const Icon(Icons.edit_outlined),
        onTap: _busy ? null : () => _choose(field, values),
      );
    }
    if (type == 'media') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.record['media_url'] != null)
            Text('الوسائط الحالية: ${widget.record['media_url']}'),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final file = await openFile(
                      acceptedTypeGroups: [
                        const XTypeGroup(
                          label: 'صورة أو فيديو',
                          extensions: ['jpg', 'jpeg', 'png', 'mp4'],
                        ),
                      ],
                    );
                    if (file != null && mounted) {
                      if (await file.length() > 20 * 1024 * 1024) {
                        setState(() => _error = 'حجم الملف يتجاوز 20 ميغابايت');
                        return;
                      }
                      setState(() {
                        _media = file;
                        _dirty = true;
                      });
                    }
                  },
            icon: const Icon(Icons.attach_file),
            label: Text(_media?.name ?? label),
          ),
        ],
      );
    }
    if (type == 'records') {
      final rows = List<Map<String, dynamic>>.from(values[key] as List? ?? []);
      values[key] = rows;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          for (var n = 0; n < rows.length; n++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (final sub in List<Map<String, dynamic>>.from(
                      field['fields'] as List,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _field(
                          sub,
                          rows[n],
                          prefix: '$controllerKey-$n-',
                        ),
                      ),
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              rows.removeAt(n);
                              _controllers.removeWhere((k, c) {
                                if (k.startsWith('$controllerKey-')) {
                                  c.dispose();
                                  return true;
                                }
                                return false;
                              });
                              values[key] = rows;
                              _dirty = true;
                            }),
                      icon: const Icon(Icons.remove_circle_outline),
                      label: const Text('إزالة الفقرة'),
                    ),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() {
                    rows.add({});
                    values[key] = rows;
                    _dirty = true;
                  }),
            icon: const Icon(Icons.add),
            label: const Text('إضافة فقرة'),
          ),
        ],
      );
    }
    if (type == 'select') {
      final options =
          List<Map<String, dynamic>>.from(field['options'] as List? ?? [])
              .where(
                (option) =>
                    !(publication &&
                        key == 'status' &&
                        !widget.session.can('publications.publish')) ||
                    option['value'] == 'draft',
              )
              .toList();
      final current = values[key]?.toString();
      return AssociationSearchableSelect<String>(
        key: ValueKey('$controllerKey-$current'),
        initialValue: options.any((o) => o['value'] == current)
            ? current
            : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('بدون اختيار')),
          for (final option in options)
            DropdownMenuItem(
              value: '${option['value']}',
              child: Text(
                associationFieldLabel(context, option),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _busy
            ? null
            : (v) => setState(() {
                values[key] = v == '' ? null : v;
                if (publication && key == 'kind') {
                  for (final name in [
                    'body',
                    'content_id',
                    'youtube_id',
                    'link',
                  ]) {
                    values[name] = null;
                    _controllers[name]?.clear();
                  }
                  if (v != 'video' &&
                      _media?.name.toLowerCase().endsWith('.mp4') == true) {
                    _media = null;
                  }
                }
                _dirty = true;
              }),
      );
    }
    final controller = _controllers.putIfAbsent(
      controllerKey,
      () => TextEditingController(
        text: type == 'lines'
            ? (values[key] as List? ?? []).join('\n')
            : (type == 'date' || type == 'datetime')
            ? _dateLabel(values[key], dateOnly: type == 'date')
            : '${values[key] ?? ''}',
      ),
    );
    return TextField(
      controller: controller,
      enabled: !_busy,
      readOnly: type == 'date' || type == 'datetime',
      keyboardType: type == 'number'
          ? TextInputType.numberWithOptions(
              signed: widget.section == 'calendar-policy',
            )
          : type == 'datetime' || type == 'date'
          ? TextInputType.datetime
          : null,
      minLines: type == 'multiline' || type == 'lines' ? 3 : 1,
      maxLines: type == 'multiline' || type == 'lines' ? 10 : 1,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        hintText: type == 'datetime' || type == 'date'
            ? 'اختر من التقويم'
            : null,
        suffixIcon: type == 'datetime' || type == 'date'
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'اختيار التاريخ والوقت',
                    onPressed: _busy
                        ? null
                        : () async {
                            final now = DateTime.now();
                            final date = await showDatePicker(
                              context: context,
                              initialDate:
                                  DateTime.tryParse(
                                    '${values[key]}',
                                  )?.toLocal() ??
                                  now,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (date == null || !mounted) return;
                            DateTime selected = date;
                            if (type == 'datetime') {
                              final time = await showTimePicker12h(
                                context: context,
                                initialTime: TimeOfDay.now(),
                              );
                              if (time == null || !mounted) return;
                              selected = DateTime(
                                date.year,
                                date.month,
                                date.day,
                                time.hour,
                                time.minute,
                              );
                            }
                            values[key] = type == 'date'
                                ? '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}'
                                : selected.toUtc().toIso8601String();
                            controller.text = _dateLabel(
                              values[key],
                              dateOnly: type == 'date',
                            );
                            setState(() => _dirty = true);
                          },
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                  IconButton(
                    tooltip: 'مسح الموعد',
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            values[key] = null;
                            controller.clear();
                            _dirty = true;
                          }),
                    icon: const Icon(Icons.close),
                  ),
                ],
              )
            : null,
      ),
      onChanged: (text) {
        values[key] = type == 'lines'
            ? text
                  .split('\n')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList()
            : type == 'number'
            ? int.tryParse(text)
            : text.trim().isEmpty
            ? null
            : text;
        setState(() => _dirty = true);
      },
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    final publication = ['messages', 'stories'].contains(widget.section);
    // Initialize optional controls that have not been touched.
    for (final field in fields) {
      final key = field['key'] as String;
      if (!_values.containsKey(key)) {
        _values[key] = switch (field['type']) {
          'bool' => false,
          'lines' || 'multi' || 'records' => <dynamic>[],
          _ => null,
        };
      }
    }
    if (publication &&
        [
          'quran',
          'hadith',
          'dua',
          'dhikr',
          'tasbih',
        ].contains(_values['kind'])) {
      _values['body'] = null;
    }
    if (widget.section == 'audio') {
      _values['surahs'] = (_values['surahs'] as List? ?? [])
          .map((n) => int.parse('$n'))
          .toList();
    }
    if (publication && !await _previewPublication()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Object data;
      if (publication || widget.section == 'circles') {
        data = Map<String, dynamic>.from(_values)..remove('media');
        if (_media != null) {
          data = FormData.fromMap({
            ...(data as Map<String, dynamic>).map(
              (key, value) =>
                  MapEntry(key, value is bool ? (value ? '1' : '0') : value),
            ),
            'media': MultipartFile.fromBytes(
              await _media!.readAsBytes(),
              filename: _media!.name,
            ),
          });
        }
      } else {
        data = {
          'record': _values,
          'version': widget.metadata['version'],
          'revision': widget.metadata['revision'],
        };
      }
      await widget.session.adminRequest(
        'POST',
        'workspace/${widget.section}',
        data: data,
      );
      if (mounted) {
        setState(() {
          _dirty = false;
          _busy = false;
        });
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = workspaceError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _previewPublication() async {
    final sourceField = fields
        .where((f) => f['key'] == 'content_id')
        .firstOrNull;
    final source = (sourceField?['options'] as List? ?? [])
        .whereType<Map>()
        .where((o) => o['value'] == _values['content_id'])
        .firstOrNull;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('معاينة قبل الحفظ'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${_values['title'] ?? ''}',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    if (source != null) ...[
                      SelectableText('${source['text'] ?? source['label']}'),
                      const SizedBox(height: 8),
                      Text('${source['source'] ?? ''}'),
                    ],
                    if (_values['body'] != null) Text('${_values['body']}'),
                    if (_media != null &&
                        !_media!.name.toLowerCase().endsWith('.mp4'))
                      FutureBuilder(
                        future: _media!.readAsBytes(),
                        builder: (context, snapshot) => snapshot.data == null
                            ? const SizedBox.shrink()
                            : Image.memory(
                                snapshot.data!,
                                errorBuilder: (c, e, s) =>
                                    const Text('تعذّر عرض الصورة'),
                              ),
                      ),
                    if (_media != null &&
                        _media!.name.toLowerCase().endsWith('.mp4'))
                      AdminMediaPreview(
                        path: _media!.path,
                        local: true,
                        video: true,
                      ),
                    if (_media == null && widget.record['media_url'] != null)
                      Text('وسائط محفوظة: ${widget.record['media_url']}'),
                    if (_values['youtube_id'] != null)
                      Text('YouTube: ${_values['youtube_id']}'),
                    if (_values['link'] != null) Text('${_values['link']}'),
                    const Divider(),
                    Text(
                      'الحالة: ${const {'draft': 'مسودة', 'scheduled': 'مجدول', 'published': 'منشور', 'hidden': 'مخفي'}[_values['status']] ?? 'بدون اختيار'}',
                    ),
                    Text('موعد النشر: ${_values['publish_at'] ?? 'لم يُحدّد'}'),
                    if (_values['expires_at'] != null)
                      Text('الانتهاء: ${_values['expires_at']}'),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('رجوع للتعديل'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('تأكيد الحفظ'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) => AdminSessionBoundary(
    session: widget.session,
    child: PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _busy) return;
        if (await workspaceConfirm(
              context,
              'ترك التعديلات؟',
              'التعديلات غير المحفوظة ستُفقد.',
            ) &&
            context.mounted) {
          setState(() => _dirty = false);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.record.isEmpty
                ? 'إضافة: ${workspaceSections[widget.section]!.$1}'
                : 'تعديل: ${workspaceSections[widget.section]!.$1}',
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.metadata['managed'] == true)
              const Padding(
                padding: EdgeInsets.only(bottom: 18),
                child: Text(
                  'الحفظ مسودة. راجع إصدار المحتوى ثم انشره من قائمة القسم.',
                ),
              ),
            if (widget.section == 'circles')
              const Padding(
                padding: EdgeInsets.only(bottom: 18),
                child: Text(
                  'الهدف جماعي تنظيمي. لا يمكن تغيير الذكر بعد وجود مساهمات أو تقليل الهدف عن المجموع.',
                ),
              ),
            if (widget.section == 'audio' &&
                widget.metadata['can_edit'] != false)
              OutlinedButton.icon(
                onPressed: _busy ? null : _importAudio,
                icon: const Icon(Icons.library_music),
                label: const Text('رفع ملفات أو اختيار وتنزيل من المصادر'),
              ),
            for (final field in fields)
              if (widget.section != 'audio' ||
                  field['key'] != 'groups' ||
                  _values['type'] == 'adhkar_recitation')
                Padding(
                  key: ValueKey('${field['key']}.$_audioImportRevision'),
                  padding: const EdgeInsets.only(bottom: 18),
                  child: widget.metadata['can_edit'] == false
                      ? _readOnlyField(field)
                      : _field(field, _values),
                ),
            if (widget.section == 'audio' &&
                _values['type'] != 'recitation' &&
                _values['url'] is String &&
                (_values['url'] as String).startsWith('https://'))
              AdminMediaPreview(
                key: ValueKey(_values['url']),
                path: _values['url'] as String,
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (widget.metadata['can_edit'] != false)
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('حفظ'),
              ),
          ],
        ),
      ),
    ),
  );
}
