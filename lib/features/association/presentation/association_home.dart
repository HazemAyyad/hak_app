import '../data/account_push.dart';
import 'association_permissions.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../account/presentation/account_sign_out_button.dart';
import 'dart:async';
import 'package:flutter/material.dart';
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
  const AssociationHome({super.key, required this.session, this.accountPush});
  final AppSession session;
  final AccountPushController? accountPush;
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

  Future<void> refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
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
          profile = {};
          forms = [];
          invitations = [];
          notices = [];
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => AssociationGuard(
        session: session,
        account: owner,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${profile['record']['full_name']}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                Center(
                  child: QrImageView(
                    data: code,
                    backgroundColor: Colors.white,
                    size: 240,
                  ),
                ),
                Text(
                  '${profile['access_code'] ?? ''}',
                  textDirection: TextDirection.ltr,
                ),
                Text(
                  tr(
                    'اعرض الرمز للموظف عند الحضور أو الاستلام',
                    'Show this code to staff at check-in or collection',
                  ),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('إغلاق', 'Close')),
                ),
              ],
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
        minimumSize: const Size(0, 56),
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
  void requests() =>
      open(AssociationPortalPage(session: session, showRequests: true));
  void details() => open(AssociationProfilePage(session: session));
  void inbox() => open(AssociationInboxPage(session: session));
  void invite([int? id]) =>
      open(AssociationInvitationsPage(session: session, invitationId: id));
  Widget tile(
    IconData icon,
    String name,
    String? subtitle,
    VoidCallback tap,
  ) => Card(
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      leading: CircleAvatar(
        backgroundColor: const Color(0xffe0f3eb),
        foregroundColor: const Color(0xff086454),
        child: Icon(icon),
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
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
        : tr('الخدمات وطلباتي', 'Services and requests');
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
    final name = profile['record']?['full_name'] ?? '';
    return AssociationGuard(
      session: session,
      account: owner,
      child: Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.light
            ? const Color(0xfff6f8f6)
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: 0,
          onDestinationSelected: (index) {
            [refresh, requests, inbox, details][index]();
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              label: tr('الرئيسية', 'Home'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.assignment_outlined),
              label: tr('طلباتي', 'Requests'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.notifications_outlined),
              label: tr('الإشعارات', 'Inbox'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              label: tr('ملفي', 'Profile'),
            ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(18),
              children: [
                if (profile.isEmpty && busy)
                  const Center(child: CircularProgressIndicator()),
                if (failure != null)
                  tile(
                    Icons.refresh,
                    tr('إعادة المحاولة', 'Retry'),
                    failure,
                    refresh,
                  ),
                if (profile.isNotEmpty) ...[
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/branding/haq_app_icon.png',
                          height: 50,
                          width: 50,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('خدمات الجمعية', 'Association services'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              tr('أهلًا، $name', 'Hello, $name'),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: card,
                        icon: const Icon(Icons.qr_code),
                        label: Text(tr('بطاقتي', 'My card')),
                      ),
                    ],
                  ),
                  if (cached)
                    Text(
                      tr(
                        'نسخة محفوظة • اسحب للتحديث',
                        'Saved copy • Pull to refresh',
                      ),
                    ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: const LinearGradient(
                        colors: [Color(0xff107761), Color(0xff06453e)],
                      ),
                    ),
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          fix != null || due != null
                              ? tr('بانتظارك', 'Needs attention')
                              : tr('خدماتي', 'My services'),
                          style: const TextStyle(color: Color(0xffc8f6eb)),
                        ),
                        Text(
                          '$title',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '$subtitle',
                          style: const TextStyle(color: Colors.white),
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
                            } else {
                              open(AssociationPortalPage(session: session));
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
                      quick(
                        Icons.assignment_outlined,
                        tr('طلباتي', 'Requests'),
                        requests,
                      ),
                      const SizedBox(width: 10),
                      quick(
                        Icons.chat_bubble_outline,
                        tr('الدعم', 'Support'),
                        support,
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
                if (profile.isEmpty)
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
