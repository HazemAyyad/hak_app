import '../data/account_push.dart';
import 'association_permissions.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../account/presentation/account_sign_out_button.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../app_refresh.dart';
import '../../../core/branding/haq_logo.dart';
import '../../account/data/app_session.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import '../data/association_portal_repository.dart';
import 'association_guard.dart';
import 'association_labels.dart';
import 'association_profile_page.dart';
import 'association_portal_page.dart';
import 'association_invitations_page.dart';
import 'association_inbox_page.dart';
import 'association_conversations_page.dart';
import 'association_pending_page.dart';

class AssociationHome extends StatefulWidget {
  const AssociationHome({
    super.key,
    required this.session,
    this.accountPush,
    this.onReturnToHaq,
  });
  final AppSession session;
  final AccountPushController? accountPush;
  final VoidCallback? onReturnToHaq;
  @override
  State<AssociationHome> createState() => _HomeState();
}

class _HomeState extends State<AssociationHome> {
  late final owner = widget.session.profile!['id'].toString();
  AppSession get session => widget.session;
  AssociationPortalRepository? repo;
  Map profile = {};
  List<Map> forms = [], invitations = [], notices = [];
  bool busy = false, cached = false;
  bool _pullRefreshing = false;
  String? failure;
  String tr(String ar, String en) =>
      associationEnglishSelected(context) ? en : ar;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        unawaited(
          showAssociationPermissions(
            context,
            session,
            widget.accountPush,
            firstVisit: true,
          ),
        );
    });
  }

  @override
  void dispose() {
    unawaited(repo?.store.close());
    super.dispose();
  }

  Future<void> refresh({bool fromPull = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      _pullRefreshing = fromPull;
      failure = null;
    });
    try {
      if (repo == null) {
        final store = await AssociationStore.open(owner);
        if (!mounted) {
          await store.close();
          return;
        }
        repo = AssociationPortalRepository(session, store);
      }
      final results = await Future.wait(
        [
          'profile',
          'forms',
          'invitations?page=1',
          'inbox?page=1',
        ].map(repo!.read),
      );
      if (!mounted || !repo!.current) return;
      List<Map> items(int i) => (results[i]['items'] as List).cast<Map>();
      setState(() {
        profile = results.first;
        forms = items(1);
        invitations = items(2);
        notices = items(3);
        cached = results.any((r) => r['_cached_at'] != null);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          failure = workspaceError(e);
          cached = profile.isNotEmpty;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          _pullRefreshing = false;
        });
      }
    }
  }

  Future<void> open(Widget page) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AssociationGuard(session: session, account: owner, child: page),
      ),
    );
    if (mounted && session.verified) await refresh();
  }

  void card() {
    final code = profile['qr_payload']?.toString();
    if (code == null || code.isEmpty) {
      details();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (ctx) => AssociationGuard(
          session: session,
          account: owner,
          child: Scaffold(
            backgroundColor: const Color(0xff124934),
            appBar: AppBar(
              backgroundColor: const Color(0xff124934),
              foregroundColor: Colors.white,
              title: Text(tr('بطاقتي', 'My card')),
            ),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${profile['record']['full_name']}',
                      style: Theme.of(
                        ctx,
                      ).textTheme.titleLarge?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: QrImageView(
                        data: code,
                        backgroundColor: Colors.white,
                        size: (MediaQuery.sizeOf(ctx).width - 48)
                            .clamp(0, 320)
                            .toDouble(),
                      ),
                    ),
                    Text(
                      '${profile['access_code'] ?? ''}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: Colors.white),
                    ),
                    Text(
                      tr(
                        'اعرض الرمز للموظف عند الحضور أو الاستلام',
                        'Show this code to staff at check-in or collection',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void support() =>
      open(AssociationCommunicationPage(session: session, module: 'support'));
  Widget quick(IconData icon, String label, VoidCallback tap) => Expanded(
    child: FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: tap,
      icon: Icon(icon),
      label: Text(label),
    ),
  );
  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
    ),
  );
  void requests() => _tab(1, showRequests: true);
  void details() => _tab(3);
  void inbox() => open(AssociationInboxPage(session: session));
  void invite([int? id]) {
    if (id == null) {
      _tab(2);
    } else {
      open(AssociationInvitationsPage(session: session, invitationId: id));
    }
  }

  void _tab(int index, {bool showRequests = false}) {
    if (index == 0) {
      unawaited(refresh());
      return;
    }
    final page = switch (index) {
      1 => AssociationPortalPage(
        session: session,
        showRequests: showRequests,
        showSignOut: false,
      ),
      2 => AssociationInvitationsPage(session: session),
      _ => AssociationProfilePage(session: session),
    };
    open(
      Builder(
        builder: (context) => Scaffold(
          body: page,
          bottomNavigationBar: _navigation(index, (next) async {
            if (next == index) return;
            final route = ModalRoute.of(context);
            await Navigator.of(context).maybePop();
            if (!mounted || route?.isCurrent != false) return;
            _tab(next);
          }),
        ),
      ),
    );
  }

  Widget _navigation(int selected, ValueChanged<int> onSelect) =>
      NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: const Color(0xff124934),
          indicatorColor: const Color(0xffdbeaca),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: Colors.white,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.bold
                  : FontWeight.w500,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? const Color(0xff124934)
                  : Colors.white,
            ),
          ),
        ),
        child: NavigationBar(
          height: 64,
          selectedIndex: selected,
          onDestinationSelected: onSelect,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              label: tr('الرئيسية', 'Home'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.assignment_outlined),
              label: tr('الخدمات', 'Services'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.event_outlined),
              label: tr('الدعوات', 'Invitations'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              label: tr('ملفي', 'Profile'),
            ),
          ],
        ),
      );
  Widget tile(IconData icon, String name, String? subtitle, VoidCallback tap) =>
      Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xffe0f3eb),
            foregroundColor: const Color(0xff086454),
            child: Icon(icon, size: 19),
          ),
          title: Text(
            name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: subtitle == null
              ? null
              : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: tap,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fix = forms
        .where((f) => f['submission']?['status'] == 'correction_requested')
        .firstOrNull;
    final due = invitations
        .where(
          (v) => v['can_respond'] == true && v['state']?['response'] == null,
        )
        .firstOrNull;
    final latest = forms.where((f) => f['submission'] != null).firstOrNull;
    final title =
        (fix != null ? tr('استكمل طلبك', 'Complete your request') : null) ??
        due?['event']?['name'] ??
        latest?['title'] ??
        tr('خدمات الجمعية', 'Services');
    final action = fix != null
        ? tr('تعديل الطلب', 'Correct request')
        : due != null
        ? tr('عرض الدعوة', 'View invitation')
        : latest != null
        ? tr('عرض طلباتي', 'View my requests')
        : tr('عرض الخدمات', 'View services');
    final status = latest?['submission']?['status'];
    final requestStatus =
        {
          'submitted': tr('قيد المراجعة', 'Under review'),
          'approved': tr('مقبول', 'Approved'),
          'draft': tr('مسودة', 'Draft'),
          'rejected': tr('مرفوض', 'Rejected'),
        }[status] ??
        tr('تصفح الخدمات المتاحة لملفك', 'Browse available services');
    final subtitle = fix != null
        ? (fix['submission']['reason'] ??
              tr('بحاجة لتصحيح', 'Correction requested'))
        : due?['message'] ?? requestStatus;
    final name = profile['record']?['full_name']?.toString() ?? '';
    return AssociationGuard(
      session: session,
      account: owner,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 12,
          title: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.asset(
                  'assets/branding/haq_app_icon.png',
                  width: 34,
                  height: 34,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  name.isEmpty
                      ? tr('خدمات الجمعية', 'Association services')
                      : tr('أهلًا، $name', 'Hello, $name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: inbox,
              icon: const Icon(Icons.notifications_outlined, size: 21),
              tooltip: tr('الإشعارات', 'Inbox'),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: OutlinedButton(
                onPressed:
                    widget.onReturnToHaq ??
                    () => Navigator.of(
                      context,
                    ).popUntil((route) => route.isFirst),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xff76988a)),
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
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
                      width: 22,
                      height: 22,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        tr('الانتقال إلى حق', 'Back to Haq'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        backgroundColor: Theme.of(context).brightness == Brightness.light
            ? const Color(0xfff6f8f6)
            : null,
        bottomNavigationBar: _navigation(0, _tab),
        body: SafeArea(
          child: AppRefreshRegion(
            onRefresh: () => refresh(fromPull: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              children: [
                if (profile.isEmpty && busy && !_pullRefreshing)
                  const Center(child: CircularProgressIndicator()),
                if (failure != null)
                  tile(
                    Icons.refresh,
                    tr('إعادة المحاولة', 'Retry'),
                    failure,
                    refresh,
                  ),
                if (profile.isNotEmpty) ...[
                  if (cached)
                    Text(
                      tr(
                        'نسخة محفوظة • اسحب للتحديث',
                        'Saved copy • Pull to refresh',
                      ),
                    ),
                  const SizedBox(height: 4),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      color: fix != null || due != null
                          ? const Color(0xffffe2a9)
                          : const Color(0xff124934),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          fix != null || due != null
                              ? tr('بانتظارك', 'Needs attention')
                              : tr('خدماتي', 'My services'),
                          style: TextStyle(
                            color: fix != null || due != null
                                ? const Color(0xff704407)
                                : const Color(0xffc8f6eb),
                          ),
                        ),
                        Text(
                          '$title',
                          style: TextStyle(
                            color: fix != null || due != null
                                ? const Color(0xff522d03)
                                : Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '$subtitle',
                          style: TextStyle(
                            color: fix != null || due != null
                                ? const Color(0xff522d03)
                                : Colors.white,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xff06453e),
                          ),
                          onPressed: () {
                            if (fix != null) {
                              open(
                                AssociationPortalFormPage(
                                  repository: repo!,
                                  formId: fix['id'] as int,
                                ),
                              );
                            } else if (due != null) {
                              invite(due['id'] as int);
                            } else if (latest != null) {
                              requests();
                            } else {
                              _tab(1);
                            }
                          },
                          child: Text(action),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      quick(Icons.qr_code, tr('بطاقتي', 'My card'), card),
                      const SizedBox(width: 10),
                      quick(
                        Icons.event_outlined,
                        tr('دعواتي', 'My invitations'),
                        () => invite(),
                      ),
                    ],
                  ),
                  heading(tr('آخر المستجدات', 'Recent updates')),
                  if (invitations.isNotEmpty)
                    tile(
                      Icons.notifications_none,
                      '${(due ?? invitations.first)['event']?['name'] ?? tr('دعواتي', 'Invitations')}',
                      due != null
                          ? tr('بانتظار ردّك', 'Awaiting your reply')
                          : invitations.first['receipt'] != null
                          ? tr('تم الاستلام', 'Collected')
                          : invitations.first['attended_at'] != null
                          ? tr('تم تسجيل الحضور', 'Checked in')
                          : tr('دعواتي واستفادتي', 'Invitations and aid'),
                      () => invite(due?['id'] as int?),
                    ),
                  if (fix != null || latest != null)
                    tile(
                      Icons.assignment_outlined,
                      '${(fix ?? latest!)['title']}',
                      fix != null
                          ? tr('بحاجة لتصحيح', 'Correction requested')
                          : requestStatus,
                      requests,
                    ),
                  if (notices.isNotEmpty)
                    tile(
                      Icons.mark_email_unread_outlined,
                      tr('الإشعارات', 'Inbox'),
                      '${notices.first['title']}',
                      inbox,
                    ),
                  if (invitations.isEmpty && notices.isEmpty && latest == null)
                    Text(tr('لا توجد إشعارات حاليًا', 'No updates yet')),
                  heading(tr('ملفي لدى الجمعية', 'My profile')),
                  tile(
                    Icons.person_outline,
                    profile['category'] ?? tr('ملفي', 'Profile'),
                    profile['family'] == null
                        ? null
                        : '${tr('أفراد الأسرة', 'Family members')} · ${profile['family'].length}',
                    details,
                  ),
                ],
                tile(
                  Icons.headset_mic_outlined,
                  tr('الدعم الفني', 'Support'),
                  null,
                  support,
                ),
                tile(
                  Icons.chat_bubble_outline,
                  tr('التواصل مع الجمعية', 'Contact the association'),
                  null,
                  () => open(
                    AssociationCommunicationPage(
                      session: session,
                      module: 'chat',
                    ),
                  ),
                ),
                tile(
                  Icons.sync,
                  tr('عملياتي المعلقة', 'Pending changes'),
                  null,
                  () => open(AssociationPendingPage(session: session)),
                ),
                AccountSignOutButton(
                  onPressed: () async {
                    await session.logout();
                    if (context.mounted && session.profile == null) {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
