import '../../association/presentation/association_labels.dart';
import 'package:flutter/material.dart';
import '../../../app_appearance.dart';
import '../../../core/branding/haq_logo.dart';

enum AdminWorkspaceArea { content, community, management }

/// A destination is supplied only after the session's permissions are checked.
class AdminWorkspaceLink {
  const AdminWorkspaceLink({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.group,
    required this.icon,
    required this.area,
    required this.onTap,
    this.onCreate,
    this.createLabel,
    this.space,
    this.homeModule,
  });

  final String id, title, subtitle, group;
  final IconData icon;
  final AdminWorkspaceArea area;
  final VoidCallback onTap;
  final VoidCallback? onCreate;
  final String? createLabel;
  final String? space, homeModule;
}

class AdminWorkspaceHome extends StatefulWidget {
  const AdminWorkspaceHome({
    super.key,
    required this.links,
    this.summary = const {},
    this.status,
    this.onRefresh,
    this.associationAccess = false,
    this.onSignOut,
  });
  final List<AdminWorkspaceLink> links;
  final Map<String, dynamic> summary;
  final String? status;
  final VoidCallback? onRefresh;
  final bool associationAccess;
  final VoidCallback? onSignOut;

  @override
  State<AdminWorkspaceHome> createState() => _AdminWorkspaceHomeState();
}

class _WorkspaceModule {
  const _WorkspaceModule(
    this.id,
    this.title,
    this.subtitle,
    this.icon,
    this.ids,
  );
  final String id, title, subtitle;
  final IconData icon;
  final List<String> ids;
}

const _applicationModules = [
  _WorkspaceModule(
    'quran',
    'القرآن الكريم',
    'السور والآيات والتفاسير والقراء',
    Icons.menu_book_outlined,
    [],
  ),
  _WorkspaceModule(
    'publications',
    'رسائل وقصص حق',
    'نشر الإدارة ومراجعة مشاركات المستخدمين',
    Icons.send_outlined,
    ['messages', 'stories', 'schedule'],
  ),
  _WorkspaceModule(
    'library',
    'المكتبة الدينية',
    'الأدعية والأحاديث والسنن والرقية والأسماء',
    Icons.menu_book_outlined,
    ['library', 'categories'],
  ),
  _WorkspaceModule(
    'catalogs',
    'الأذكار وسكينة والرئيسية',
    'المحتوى والمجموعات والمشاعر ورمضان',
    Icons.spa_outlined,
    [
      'adhkar-items',
      'adhkar-groups',
      'sakinah',
      'daily',
      'articles',
      'moods',
      'ramadan',
      'smart-reminders',
      'calendar-policy',
    ],
  ),
  _WorkspaceModule(
    'audio',
    'الصوتيات ومصادر القرآن',
    'الأذان والتلاوات والتنبيهات والتفسير',
    Icons.headphones_outlined,
    ['audio', 'tafsirs'],
  ),
  _WorkspaceModule(
    'languages',
    'اللغات والترجمات',
    'ترجمة الواجهة والمحتوى ومراجعة المصادر',
    Icons.translate,
    ['languages'],
  ),
  _WorkspaceModule(
    'community',
    'مجتمع حق',
    'الحلقات والتعليقات والبلاغات',
    Icons.forum_outlined,
    ['circles', 'entries', 'reports'],
  ),
  _WorkspaceModule(
    'services',
    'المساعد والاشتراكات',
    'الاستخدام والميزانية وحالة الخدمات',
    Icons.auto_awesome_outlined,
    ['assistant', 'service-settings', 'subscriptions', 'health'],
  ),
];
const _associationModules = [
  _WorkspaceModule(
    'beneficiaries',
    'المستفيدون',
    'الملفات وأفراد الأسرة وملاحظات الموظفين',
    Icons.people_outline,
    [],
  ),
  _WorkspaceModule(
    'requests',
    'الطلبات والموافقات',
    'طلبات الخدمات ومراجعتها واتخاذ القرار',
    Icons.fact_check_outlined,
    [],
  ),
  _WorkspaceModule(
    'forms',
    'النماذج والخدمات',
    'النماذج والحقول والفئات المستهدفة',
    Icons.description_outlined,
    [],
  ),
  _WorkspaceModule(
    'categories',
    'الفئات والأكواد',
    'فئات متعددة للمستفيد وخدماتها',
    Icons.sell_outlined,
    [],
  ),
  _WorkspaceModule(
    'events',
    'الفعاليات والدعوات',
    'الفعاليات والترشيح ومتابعة الدعوات',
    Icons.event_outlined,
    [],
  ),
  _WorkspaceModule(
    'scan',
    'الحضور والتسليم',
    'مسح الرمز وتسجيل الحضور والتسليم',
    Icons.qr_code_scanner,
    [],
  ),
  _WorkspaceModule(
    'reports',
    'تقارير الجمعية',
    'الدعوات والحضور والاستفادة والتصدير',
    Icons.bar_chart_outlined,
    [],
  ),
  _WorkspaceModule(
    'legacy',
    'بقية خدمات الجمعية',
    'البرامج ورمضان والتوظيف والمناطق والدفعات',
    Icons.apartment_outlined,
    [],
  ),
];
const _communicationModules = [
  _WorkspaceModule(
    'notifications',
    'الإشعارات الموجهة',
    'إنشاء وإرسال وجدولة ومتابعة التأكيد',
    Icons.notifications_outlined,
    [],
  ),
  _WorkspaceModule(
    'chat',
    'الدردشة',
    'محادثات المستفيدين والموظفين والمجموعات',
    Icons.forum_outlined,
    [],
  ),
  _WorkspaceModule(
    'support',
    'الدعم الفني',
    'تذاكر مستقلة حسب اختصاص الموظف',
    Icons.headset_mic_outlined,
    [],
  ),
  _WorkspaceModule(
    'calls',
    'سجل المكالمات',
    'اتصالات الموظفين بالمستفيدين',
    Icons.phone_outlined,
    [],
  ),
];
const _administrationModules = [
  _WorkspaceModule(
    'team',
    'الموظفون والصلاحيات',
    'فريق الإدارة ونطاق وصول كل عضو',
    Icons.groups_outlined,
    ['team'],
  ),
  _WorkspaceModule(
    'accounts',
    'الحسابات والأجهزة',
    'حسابات التطبيق وحالة الوصول للمجتمع',
    Icons.smartphone_outlined,
    ['accounts'],
  ),
  _WorkspaceModule(
    'settings',
    'إعدادات النظام',
    'إعدادات عرض المصادر والحواشي',
    Icons.tune_outlined,
    ['settings'],
  ),
  _WorkspaceModule(
    'audit',
    'سجل التدقيق والمسح',
    'متابعة إجراءات فريق إدارة التطبيق',
    Icons.history,
    ['audit'],
  ),
  _WorkspaceModule(
    'sync',
    'طابور المزامنة',
    'عمليات معلقة ونتائج المزامنة والتعارضات',
    Icons.sync_outlined,
    [],
  ),
  _WorkspaceModule(
    'usage',
    'تقارير استخدام التطبيق',
    'الحسابات المرتبطة والنشاط والتنزيلات',
    Icons.bar_chart_outlined,
    [],
  ),
];

class _AdminWorkspaceHomeState extends State<AdminWorkspaceHome> {
  final _search = TextEditingController();
  String _space = 'home', _query = '';
  bool _searching = false;
  _WorkspaceModule? _module;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AdminWorkspaceLink> _links(_WorkspaceModule module) => widget.links
      .where(
        (link) =>
            (module.ids.contains(link.id) && link.space == null) ||
            (link.homeModule == module.id && link.space == _space),
      )
      .toList();
  bool get _administration => widget.links.any(
    (link) =>
        ['team', 'accounts', 'settings', 'audit'].contains(link.id) ||
        link.space == 'administration',
  );
  bool get _hasApplication => widget.links.any(
    (link) =>
        link.space == 'application' ||
        (link.space == null &&
            _applicationModules.any((module) => module.ids.contains(link.id))),
  );
  List<String> get _spaces => [
    'home',
    if (widget.associationAccess) 'association',
    if (_hasApplication) 'application',
    if (widget.links.any(
      (link) => link.id == 'push' || link.space == 'communication',
    ))
      'communication',
    if (_administration) 'administration',
  ];
  String _title(String space) => switch (space) {
    'home' => 'الرئيسية',
    'association' => 'الجمعية',
    'application' => 'التطبيق',
    'communication' => 'التواصل',
    _ => 'الإدارة',
  };
  IconData _icon(String space) => switch (space) {
    'home' => Icons.grid_view_outlined,
    'association' => Icons.apartment_outlined,
    'application' => Icons.smartphone_outlined,
    'communication' => Icons.forum_outlined,
    _ => Icons.tune_outlined,
  };

  @override
  void didUpdateWidget(covariant AdminWorkspaceHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_spaces.contains(_space)) {
      _space = 'home';
      _module = null;
    }
    if (_module != null && _links(_module!).isEmpty) {
      _module = null;
    }
  }

  void _select(String space) => setState(() {
    _space = space;
    _module = null;
    _searching = false;
    _query = '';
    _search.clear();
    FocusManager.instance.primaryFocus?.unfocus();
  });
  String _normalize(String value) => value
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp('[\u064B-\u065F\u0670ـ]'), '')
      .toLowerCase();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final results = widget.links
        .where(
          (link) => _normalize(
            '${link.title} ${link.subtitle} ${link.group} ${associationText(context, link.title)} ${associationText(context, link.subtitle)}',
          ).contains(_normalize(_query.trim())),
        )
        .toList();
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        toolbarHeight: 78,
        automaticallyImplyLeading: false,
        backgroundColor: palette.black
            ? AppPalette.blackSurface
            : const Color(0xFF102A43),
        foregroundColor: Colors.white,
        titleSpacing: 16,
        title: FittedBox(
          alignment: AlignmentDirectional.centerStart,
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                haqLogoAsset(darkBackground: true),
                width: 46,
                height: 46,
                semanticLabel: 'حق',
              ),
              const SizedBox(width: 9),
              const AssociationText(
                'الإدارة',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        actions: [
          _headerButton(
            'البحث في الإدارة',
            Icons.search,
            () => setState(() {
              _searching = !_searching;
              _query = '';
              _search.clear();
            }),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 145),
            child: OutlinedButton(
              key: const ValueKey('admin-open-haq'),
              onPressed: () => Navigator.maybePop(context, true),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF456073)),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    haqLogoAsset(darkBackground: true),
                    width: 24,
                    height: 24,
                  ),
                  const SizedBox(width: 6),
                  const Flexible(
                    child: AssociationText(
                      'الانتقال إلى حق',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      bottomNavigationBar: Material(
        color: palette.surface,
        child: SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: palette.border)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
            child: Row(
              children: [
                for (final space in _spaces)
                  Expanded(
                    child: Semantics(
                      selected: _space == space,
                      button: true,
                      child: InkWell(
                        key: ValueKey('admin-space-$space'),
                        borderRadius: BorderRadius.circular(15),
                        onTap: () => _select(space),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(
                            vertical: 7,
                            horizontal: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _space == space
                                ? palette.paleTeal
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _icon(space),
                                size: 21,
                                color: _space == space
                                    ? palette.tealHeading
                                    : palette.muted,
                              ),
                              const SizedBox(height: 5),
                              AssociationText(
                                _title(space),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: _space == space
                                      ? palette.tealHeading
                                      : palette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              key: ValueKey('workspace-$_space-${_module?.id ?? 'index'}'),
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: _searching
                  ? _searchResults(context, palette, results)
                  : _module != null
                  ? _modulePage(context, palette, _module!)
                  : switch (_space) {
                      'home' => _overview(context, palette),
                      'application' => _application(context, palette),
                      'association' => [
                        ..._pageHeading(
                          context,
                          'مساحة الجمعية',
                          'المستفيدون والخدمات والفعاليات',
                        ),
                        if (widget.status != null)
                          _notice(palette, widget.status!),
                        if (widget.status != null && widget.onRefresh != null)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              onPressed: widget.onRefresh,
                              icon: const Icon(Icons.refresh),
                              label: const AssociationText('إعادة المحاولة'),
                            ),
                          ),
                        if (widget.status == null &&
                            !_associationModules.any(
                              (module) => _links(module).isNotEmpty,
                            ))
                          _notice(
                            palette,
                            'لا توجد أقسام جمعية متاحة ضمن صلاحيات حسابك.',
                          ),
                        ..._moduleGrid(palette, _associationModules),
                      ],
                      'communication' => [
                        ..._pageHeading(
                          context,
                          'مساحة التواصل',
                          'الإشعارات والدردشة والدعم الفني',
                        ),
                        ..._moduleGrid(palette, _communicationModules),
                        for (final link in widget.links.where(
                          (link) => link.id == 'push',
                        ))
                          _linkTile(palette, link),
                      ],
                      _ => [
                        ..._pageHeading(
                          context,
                          'مساحة الإدارة',
                          'الموظفون والصلاحيات وإعدادات النظام',
                        ),
                        ..._moduleGrid(palette, _administrationModules),
                      ],
                    },
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerButton(String label, IconData icon, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: IconButton.outlined(
          tooltip: associationText(context, label),
          onPressed: onTap,
          icon: Icon(icon, size: 19),
          style: IconButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFF456073)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );

  List<Widget> _pageHeading(
    BuildContext context,
    String title,
    String subtitle,
  ) => [
    if (_module != null)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => setState(() => _module = null),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: AssociationText('مساحة ${_title(_space)}'),
        ),
      ),
    AssociationText(
      title,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: AppPalette.of(context).heading,
      ),
    ),
    const SizedBox(height: 6),
    AssociationText(
      subtitle,
      style: TextStyle(
        fontSize: 12,
        height: 1.7,
        color: AppPalette.of(context).muted,
      ),
    ),
    const SizedBox(height: 20),
  ];

  List<Widget> _overview(BuildContext context, AppPalette palette) {
    final canScan = widget.links.any(
      (link) => link.space == 'association' && link.homeModule == 'scan',
    );
    final canOpenNotifications = widget.links.any(
      (link) =>
          link.space == 'communication' && link.homeModule == 'notifications',
    );
    final creates = widget.links
        .where((link) => link.id == 'messages' && link.onCreate != null)
        .toList();
    final followups = widget.links
        .where(
          (link) => [
            'entries',
            'reports',
            'schedule',
            'association:submissions',
            'association:beneficiaries',
            'association:invitations',
          ].contains(link.id),
        )
        .toList();
    final indicators = widget.summary.entries
        .where((entry) => entry.value != null)
        .toList();
    return [
      ..._pageHeading(
        context,
        'نظرة عامة',
        'كل إجراء في مكانه، وأولوياتك أمامك',
      ),
      if (indicators.isNotEmpty)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final indicator in indicators)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.all(12),
                  decoration: _decoration(palette, 15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AssociationText(
                        indicator.key,
                        style: TextStyle(fontSize: 10, color: palette.muted),
                      ),
                      const SizedBox(height: 8),
                      AssociationText(
                        '${indicator.value}',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: palette.heading,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      if (indicators.isNotEmpty) const SizedBox(height: 15),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canScan) ...[
            Expanded(
              child: _quickTile(
                palette,
                'الحضور والتسليم',
                Icons.qr_code_scanner,
                () => setState(() {
                  _space = 'association';
                  _module = _associationModules.firstWhere(
                    (module) => module.id == 'scan',
                  );
                }),
              ),
            ),
            const SizedBox(width: 7),
          ],
          if (creates.isNotEmpty) ...[
            Expanded(
              child: _quickTile(
                palette,
                'رسالة جديدة',
                Icons.add,
                creates.first.onCreate!,
                primary: true,
              ),
            ),
            const SizedBox(width: 7),
          ],
          if (canOpenNotifications)
            Expanded(
              child: _quickTile(
                palette,
                'إشعار موجه',
                Icons.notifications_outlined,
                () => setState(() {
                  _space = 'communication';
                  _module = _communicationModules.first;
                }),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      Container(
        decoration: _decoration(palette, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: AssociationText(
                      'يحتاج متابعتك',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: palette.heading,
                      ),
                    ),
                  ),
                  AssociationText(
                    'اختصارات',
                    style: TextStyle(fontSize: 10, color: palette.muted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
            if (followups.isEmpty)
              const Padding(
                padding: EdgeInsets.all(18),
                child: AssociationText(
                  'لا توجد اختصارات متابعة ضمن صلاحياتك الحالية.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            for (final link in followups) _followup(palette, link),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (widget.status != null) _notice(palette, widget.status!),
      if (widget.onRefresh != null)
        TextButton.icon(
          onPressed: widget.onRefresh,
          icon: const Icon(Icons.refresh),
          label: const AssociationText('تحديث المؤشرات'),
        ),
      if (widget.onSignOut != null)
        TextButton.icon(
          onPressed: widget.onSignOut,
          icon: const Icon(Icons.logout),
          label: const AssociationText('تسجيل الخروج'),
        ),
      if (_hasApplication)
        TextButton.icon(
          onPressed: () => _select('application'),
          icon: const Icon(Icons.folder_open_outlined, size: 18),
          label: const AssociationText('كل الأقسام الحالية المحفوظة'),
        ),
    ];
  }

  Widget _quickTile(
    AppPalette palette,
    String title,
    IconData icon,
    VoidCallback onTap, {
    bool primary = false,
  }) => Material(
    color: primary ? palette.tealHeading : palette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
      side: BorderSide(color: primary ? palette.tealHeading : palette.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(
          children: [
            Icon(
              icon,
              size: 22,
              color: primary
                  ? (palette.dark ? Colors.black : Colors.white)
                  : palette.heading,
            ),
            const SizedBox(height: 8),
            AssociationText(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.7,
                color: primary
                    ? (palette.dark ? Colors.black : Colors.white)
                    : palette.heading,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _followup(AppPalette palette, AdminWorkspaceLink link) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: palette.paleTeal,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(link.icon, size: 19, color: palette.tealHeading),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AssociationText(
                link.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: palette.heading,
                ),
              ),
              const SizedBox(height: 4),
              AssociationText(
                link.subtitle,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.7,
                  color: palette.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: link.onTap,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 38),
            side: BorderSide(color: palette.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const AssociationText('فتح', style: TextStyle(fontSize: 11)),
        ),
      ],
    ),
  );

  List<Widget> _application(BuildContext context, AppPalette palette) => [
    ..._pageHeading(
      context,
      'مساحة التطبيق',
      'المحتوى والمجتمع وخدمات التطبيق',
    ),
    _notice(
      palette,
      'كل الأقسام الحالية المحفوظة',
      icon: Icons.folder_open_outlined,
    ),
    ..._moduleGrid(palette, _applicationModules),
  ];

  List<Widget> _moduleGrid(AppPalette palette, List<_WorkspaceModule> modules) {
    final available = modules
        .where((module) => _links(module).isNotEmpty)
        .toList();
    return [
      for (var index = 0; index < available.length; index += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 11),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _moduleCard(palette, available[index])),
                const SizedBox(width: 11),
                Expanded(
                  child: index + 1 < available.length
                      ? _moduleCard(palette, available[index + 1])
                      : const SizedBox(),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _moduleCard(AppPalette palette, _WorkspaceModule module) => Material(
    color: palette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: palette.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: ValueKey('admin-module-${module.id}'),
      onTap: () => setState(() => _module = module),
      child: Container(
        constraints: const BoxConstraints(minHeight: 136),
        padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(module.icon, size: 23, color: palette.tealHeading),
            const SizedBox(height: 13),
            AssociationText(
              module.title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: palette.heading,
              ),
            ),
            const SizedBox(height: 7),
            AssociationText(
              module.subtitle,
              style: TextStyle(fontSize: 11, height: 1.8, color: palette.muted),
            ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _modulePage(
    BuildContext context,
    AppPalette palette,
    _WorkspaceModule module,
  ) => [
    ..._pageHeading(context, module.title, module.subtitle),
    ...[
      for (final link in _links(module)) ...[
        _linkTile(palette, link),
        if (link.onCreate != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: link.onCreate,
              icon: const Icon(Icons.add),
              label: AssociationText(link.createLabel!),
            ),
          ),
      ],
    ],
  ];

  List<Widget> _searchResults(
    BuildContext context,
    AppPalette palette,
    List<AdminWorkspaceLink> results,
  ) => [
    TextField(
      controller: _search,
      autofocus: true,
      onChanged: (value) => setState(() => _query = value),
      decoration: InputDecoration(
        hintText: associationText(context, 'ابحث في أقسام الإدارة…'),
        prefixIcon: const Icon(Icons.search),
        suffixIcon: IconButton(
          tooltip: associationText(context, 'إغلاق البحث'),
          onPressed: () => setState(() {
            _searching = false;
            _query = '';
            _search.clear();
          }),
          icon: const Icon(Icons.close),
        ),
        filled: true,
        fillColor: palette.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    const SizedBox(height: 20),
    if (results.isEmpty)
      const Padding(
        padding: EdgeInsets.all(20),
        child: AssociationText('ما في أقسام مطابقة للبحث'),
      ),
    for (final link in results) _linkTile(palette, link),
  ];

  BoxDecoration _decoration(AppPalette palette, double radius) => BoxDecoration(
    color: palette.surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: palette.border),
  );
  Widget _notice(
    AppPalette palette,
    String text, {
    IconData icon = Icons.info_outline,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.all(13),
    decoration: _decoration(palette, 13),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: palette.tealHeading),
        const SizedBox(width: 9),
        Expanded(
          child: AssociationText(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.8,
              color: palette.tealHeading,
            ),
          ),
        ),
      ],
    ),
  );
  Widget _linkTile(AppPalette palette, AdminWorkspaceLink link) => Card(
    color: palette.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
      side: BorderSide(color: palette.border),
    ),
    child: ListTile(
      key: ValueKey('admin-link-${link.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
      leading: Icon(link.icon, color: palette.tealHeading, size: 22),
      title: AssociationText(
        link.title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: palette.heading,
        ),
      ),
      subtitle: AssociationText(
        link.subtitle,
        style: TextStyle(fontSize: 11, height: 1.8, color: palette.muted),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: link.onTap,
    ),
  );
}
