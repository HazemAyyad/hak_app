import '../../association/presentation/association_permissions.dart';
import '../../../app_loading.dart';
import '../../../core/localization/ui_text.dart';
import 'account_labels.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../association/presentation/association_portal_page.dart';
import '../../association/presentation/association_questions.dart'
    show associationDeviceLocation;
import '../../association/presentation/association_inbox_page.dart';
import '../../association/data/account_push.dart';
import '../../association/presentation/association_conversations_page.dart';
import '../../association/presentation/association_home.dart';
import '../../association/presentation/association_profile_page.dart';
import '../../association/presentation/association_pending_page.dart';
import '../../association/presentation/association_invitations_page.dart';
import 'package:share_plus/share_plus.dart';
import '../../sharing/share_card.dart';
import '../../quran/presentation/quran_account.dart';
import '../../quran/presentation/quran_widgets.dart';
import '../../quran/data/quran_sync.dart';
import '../../religious_content/data/religious_controller.dart';
import '../../religious_activity/data/activity_controller.dart';
import '../data/google_account.dart';
import '../data/facebook_account.dart';
import '../data/haq_backup.dart';
import '../../../app_appearance.dart';
import '../../../core/localization/app_localization.dart';
import '../data/app_session.dart';
import 'app_account_page.dart';

class AccountHubPage extends StatelessWidget {
  const AccountHubPage({
    super.key,
    required this.controller,
    this.beforeBackup,
    this.onRestored,
    this.appSession,
    this.accountPush,
    this.onOpenAdmin,
    this.onReturnToHaq,
  });
  final ReligiousController controller;
  final AppSession? appSession;
  final AccountPushController? accountPush;
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onReturnToHaq;
  final Future<void> Function()? beforeBackup, onRestored;
  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.of(context).tealHeading,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppPalette.of(context).tealHeading,
        ),
      ),
    ),
    child: ListenableBuilder(
      listenable: controller.quran.account,
      builder: (context, _) => QuranAccountPage(
        controller: controller.quran,
        appSession: appSession,
        details: Column(
          children: [
            if (appSession != null)
              _AppAccessPanel(
                session: appSession!,
                accountPush: accountPush,
                onOpenAdmin: onOpenAdmin,
                onReturnToHaq: onReturnToHaq,
              ),
            Card(
              child: ExpansionTile(
                key: const ValueKey('account-tools-disclosure'),
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(
                  context.tr(
                    'account.simple.tools',
                    fallback: 'إعدادات الحساب والحفظ',
                  ),
                ),
                children: [
                  Builder(
                    builder: (context) =>
                        FutureBuilder<ReligiousActivityController>(
                          future: controller.activity,
                          builder: (context, result) {
                            if (result.hasError) {
                              return Padding(
                                padding: EdgeInsets.all(18),
                                child: Text(
                                  context.accountLabel(
                                    'تعذّر فتح بيانات النشاط؛ أعد فتح الصفحة للمحاولة.',
                                  ),
                                ),
                              );
                            }
                            if (!result.hasData) {
                              return const AppLoadingSkeleton();
                            }
                            return _AccountTools(
                              key: ValueKey(result.data!.scope),
                              controller: controller,
                              activity: result.data!,
                              beforeBackup: beforeBackup,
                              onRestored: onRestored,
                            );
                          },
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AppAccessPanel extends StatelessWidget {
  const _AppAccessPanel({
    required this.session,
    this.accountPush,
    this.onOpenAdmin,
    this.onReturnToHaq,
  });
  final AppSession session;
  final AccountPushController? accountPush;
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onReturnToHaq;
  bool get _hasBeneficiaryProfile =>
      session.profile?['beneficiary_access'] as bool? ??
      session.areas.contains('association');
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Column(
      key: const ValueKey('account-access-options'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (session.profile != null) ...[
          if (session.profile?['beneficiary_location_required'] == true)
            _AccountAccessTile(
              onPressed: !session.verified
                  ? null
                  : () async {
                      try {
                        final location = await associationDeviceLocation(
                          context,
                        );
                        if (!context.mounted) return;
                        await session.verifyAssociationLocation(location);
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              Localizations.localeOf(context).languageCode ==
                                      'ar'
                                  ? 'تعذّر التحقق من موقعك. فعّل الموقع وتحقق من أنك في دولة مسموحة.'
                                  : 'Location could not be verified. Enable location and check that you are in an eligible country.',
                            ),
                          ),
                        );
                      }
                    },
              icon: const Icon(Icons.my_location),
              title: Text(
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'تحقق من موقعك لفتح خدمات الجمعية'
                    : 'Verify your location to open association services',
              ),
            ),
          if (_hasBeneficiaryProfile) ...[
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => showAssociationPermissions(
                      context,
                      session,
                      accountPush,
                    )
                  : null,
              icon: const Icon(Icons.security_outlined),
              title: const Text('صلاحيات خدمات الجمعية'),
            ),
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AssociationHome(
                          session: session,
                          accountPush: accountPush,
                          onReturnToHaq: onReturnToHaq,
                        ),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.home_work_outlined),
              title: Text(
                Localizations.localeOf(context).languageCode == 'en'
                    ? 'Beneficiary home'
                    : 'بوابة المستفيد',
              ),
            ),
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AssociationProfilePage(session: session),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.badge_outlined),
              title: const Text('ملفي لدى الجمعية ورمزي'),
            ),
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AssociationInvitationsPage(session: session),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.event_available_outlined),
              title: const Text('دعواتي واستفادتي'),
            ),
          ],
          _AccountAccessTile(
            onPressed: session.verified
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AssociationCommunicationPage(
                        session: session,
                        module: 'support',
                      ),
                    ),
                  )
                : null,
            icon: const Icon(Icons.headset_mic_outlined),
            title: Text(context.tr('account.support.title')),
            subtitle: context.tr('account.support.description'),
          ),
          if (_hasBeneficiaryProfile)
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AssociationCommunicationPage(
                          session: session,
                          module: 'chat',
                        ),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.forum_outlined),
              title: const Text('التواصل مع الجمعية'),
            ),
          if (_hasBeneficiaryProfile)
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AssociationPendingPage(session: session),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.sync),
              title: const Text('عملياتي المعلقة'),
            ),
          if (accountPush != null)
            ListenableBuilder(
              listenable: accountPush!,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('إشعارات حسابي على الهاتف'),
                    subtitle: Text(
                      accountPush!.active && accountPush!.nativeVoiceReady
                          ? 'مفعّلة لهذا الحساب'
                          : accountPush!.active
                          ? 'الإشعارات مفعّلة، بانتظار تسجيل المكالمات الواردة'
                          : accountPush!.available
                          ? 'يمكن تفعيلها بإذن إشعارات الهاتف'
                          : 'الإشعارات محفوظة داخل حسابك',
                    ),
                    value: accountPush!.wanted,
                    onChanged: accountPush!.busy || !session.verified
                        ? null
                        : accountPush!.setEnabled,
                  ),
                  if (accountPush!.wanted &&
                      (!accountPush!.active ||
                          !accountPush!.nativeVoiceReady) &&
                      accountPush!.available)
                    TextButton(
                      onPressed: accountPush!.busy
                          ? null
                          : () => accountPush!.reconcile(
                              requestPermission: true,
                              force: true,
                            ),
                      child: const Text('تفعيل إشعارات الهاتف'),
                    ),
                  if (accountPush!.error != null) Text(accountPush!.error!),
                ],
              ),
            ),
          _AccountAccessTile(
            onPressed: session.verified
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AssociationInboxPage(session: session),
                    ),
                  )
                : null,
            icon: const Icon(Icons.notifications_outlined),
            title: const Text('إشعارات حسابي'),
          ),
          if (_hasBeneficiaryProfile)
            _AccountAccessTile(
              onPressed: session.verified
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AssociationPortalPage(session: session),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.volunteer_activism_outlined),
              title: const Text('خدمات الجمعية وطلباتي'),
            ),
          if (session.admin && onOpenAdmin != null)
            _AccountAccessTile(
              onPressed: onOpenAdmin,
              icon: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(context.tr('admin.title')),
            ),
          if (!session.verified)
            TextButton(
              onPressed: session.refresh,
              child: Text(context.tr('common.retry')),
            ),
          if (_hasBeneficiaryProfile &&
              session.verified &&
              session.areas.length == 1)
            _AccountAccessTile(
              icon: const Icon(Icons.link),
              onPressed: session.busy
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => LinkAccountPage(session: session),
                      ),
                    ),
              title: Text(context.tr('account.link')),
            ),
        ],
        if (session.profile != null && session.error != null)
          Text(context.tr(session.error!)),
      ],
    ),
  );
}

class _AccountAccessTile extends StatelessWidget {
  const _AccountAccessTile({
    required this.icon,
    required this.title,
    this.onPressed,
    this.subtitle,
  });
  final Widget icon, title;
  final VoidCallback? onPressed;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: IconTheme(
        data: IconThemeData(color: AppPalette.of(context).tealHeading),
        child: icon,
      ),
      title: title,
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(
        Directionality.of(context) == TextDirection.rtl
            ? Icons.chevron_left
            : Icons.chevron_right,
      ),
      enabled: onPressed != null,
      onTap: onPressed,
    ),
  );
}

class _AccountTools extends StatefulWidget {
  const _AccountTools({
    super.key,
    required this.controller,
    required this.activity,
    this.beforeBackup,
    this.onRestored,
  });
  final ReligiousController controller;
  final ReligiousActivityController activity;
  final Future<void> Function()? beforeBackup, onRestored;
  @override
  State<_AccountTools> createState() => _AccountToolsState();
}

class _AccountToolsState extends State<_AccountTools> {
  bool working = false;
  String? message;
  late final backup = HaqBackup(widget.activity, widget.controller);
  String get scope => widget.activity.scope;
  QuranAccount get account => widget.controller.quran.account;
  Future<void> _run(Future<void> Function() job) async {
    if (working) return;
    setState(() {
      working = true;
      message = null;
    });
    try {
      await job();
    } catch (e) {
      if (mounted) {
        setState(
          () => message = e is FormatException
              ? e.message.toString()
              : context.accountLabel(
                  'تعذّر إكمال العملية. بياناتك المحلية محفوظة؛ حاول مجددًا.',
                ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => working = false);
      }
    }
  }

  Future<void> _export() => _run(() async {
    await widget.beforeBackup?.call();
    final archive = await backup.capture();
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox;
    final result = await SharePlus.instance.share(
      ShareParams(
        title: 'نسخة حق الاحتياطية',
        text: ShareCardContent.signature,
        files: [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(archive.encode())),
            mimeType: 'application/json',
            name: 'haq-${DateTime.now().millisecondsSinceEpoch}.json',
          ),
        ],
        fileNameOverrides: ['haq-backup.json'],
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ),
    );
    if (mounted) {
      setState(
        () => message = result.status == ShareResultStatus.dismissed
            ? context.accountLabel('أُغلقت نافذة مشاركة النسخة.')
            : context.accountLabel(
                'أُعدّت النسخة وأُرسلت لواجهة الحفظ أو المشاركة.',
              ),
      );
    }
  });
  Future<void> _import() => _run(() async {
    final picked = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'نسخة حق',
          extensions: ['json'],
          mimeTypes: ['application/json'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (picked == null) return;
    if (await picked.length() > HaqBackupArchive.maxBytes) {
      throw const FormatException('الملف يتجاوز 8 ميغابايت');
    }
    final archive = HaqBackupArchive.decode(await picked.readAsString());
    backup.validate(archive);
    if (!mounted) return;
    bool replace = false;
    final selectedScope = scope;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(context.accountLabel('معاينة النسخة')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(accountBackupDate(context, archive.created)),
                Text(
                  accountBackupCounts(
                    context,
                    archive.personal.length,
                    archive.events.length,
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    context.accountLabel('استبدال المحفوظات والإعدادات'),
                  ),
                  value: replace,
                  onChanged: (v) => update(() => replace = v),
                ),
                Text(
                  replace
                      ? context.accountLabel(
                          'ستُستبدل المفضلة والتقدم والعناصر الشخصية والإعدادات. يبقى سجل النشاط ويُدمج دون تكرار.',
                        )
                      : context.accountLabel(
                          'تُضاف العناصر غير الموجودة. تبقى تعديلاتك الحالية والعناصر المحذوفة من الحساب.',
                        ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.accountLabel(
                    'تُستعاد الإعدادات والموقع المختار أيضًا. أذونات الجهاز والتنزيلات وتسجيل الدخول تبقى مستقلة.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.accountLabel('إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.accountLabel('تأكيد الاستعادة')),
            ),
          ],
        ),
      ),
    );
    if (confirm != true || !mounted || scope != selectedScope) return;
    await widget.beforeBackup?.call();
    await backup.restore(archive, replace: replace);
    try {
      await widget.onRestored?.call();
    } catch (_) {
      if (mounted) {
        setState(
          () => message = context.accountLabel(
            'تمت استعادة البيانات. تعذّر تحديث التنبيهات؛ راجع إعداداتها.',
          ),
        );
      }
      return;
    }
    if (mounted) {
      setState(
        () => message = context.accountLabel(
          'تمت الاستعادة على هذا الجهاز. راجع حالة المزامنة أدناه.',
        ),
      );
    }
  });
  Future<void> _edit() async {
    final name = TextEditingController(
      text: account.profile?['name'] as String? ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.accountLabel('إعدادات الحساب')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: context.accountLabel('الاسم'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.accountLabel('إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.accountLabel('حفظ')),
          ),
        ],
      ),
    );
    if (save == true && mounted) {
      await _run(() async {
        final done = await account.updateProfile(null, name.text);
        if (mounted) {
          setState(
            () => message = done
                ? context.accountLabel('تم حفظ الحساب')
                : account.error,
          );
        }
      });
    }
    name.dispose();
  }

  Future<void> _link() => _run(() async {
    final token = await HaqGoogleAccount.token(fresh: true);
    if (token != null) {
      final done = await account.google(token, link: true);
      if (mounted) {
        setState(
          () => message = done
              ? context.accountLabel('تم ربط حساب Google')
              : account.error,
        );
      }
    }
  });
  Future<void> _delete() async {
    final password = TextEditingController(),
        confirmation = TextEditingController();
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.accountLabel('حذف حساب حق')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.accountLabel(
                  'سيُحذف الحساب وبياناته السحابية نهائيًا. صدّر نسخة أولًا إذا احتجتها. تبقى النسخة المحلية معزولة على هذا الجهاز ولا تُنقل للضيف. حذف حساب حق لا يلغي تجديد اشتراك المتجر؛ ألغِ التجديد من إعدادات اشتراكات Google Play أو Apple قبل الحذف إذا أردت إيقاف الدفع.',
                ),
              ),
              if (account.profile?['password_enabled'] != false)
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: context.accountLabel('كلمة المرور'),
                  ),
                ),
              TextField(
                controller: confirmation,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: context.accountLabel('اكتب DELETE للتأكيد'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.accountLabel('إلغاء')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, confirmation.text == 'DELETE'),
            child: Text(context.accountLabel('حذف الحساب نهائيًا')),
          ),
        ],
      ),
    );
    if (agreed == true && mounted) {
      await _run(() async {
        String? token;
        FacebookCredential? facebook;
        if (account.profile?['password_enabled'] == false) {
          if (account.profile?['google_linked'] == true) {
            token = await HaqGoogleAccount.token(fresh: true);
            if (token == null) return;
          } else {
            facebook = await HaqFacebookAccount.credential(
              account.dio,
              fresh: true,
            );
            if (facebook == null) return;
          }
        }
        final done = await account.deleteAccount(
          password: password.text,
          googleToken: token,
          facebookToken: facebook?.token,
          facebookNonce: facebook?.nonce,
        );
        if (mounted) {
          setState(
            () => message = done
                ? context.accountLabel('تم حذف الحساب والعودة لبيانات الضيف')
                : account.error,
          );
        }
      });
    }
    password.dispose();
    confirmation.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([account, widget.controller, widget.activity]),
    builder: (context, _) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.accountLabel('محفوظاتك وتقدمك'),
                  style: qText(context, size: 19, weight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Text(
                  context.accountLabel(
                    account.profile == null
                        ? 'محفوظاتك محفوظة على هذا الجهاز. سجّل الدخول للاحتفاظ بها مع حسابك.'
                        : 'محفوظاتك وتقدمك مرتبطة بحسابك وتُحفظ تلقائيًا عند الاتصال.',
                  ),
                  style: qText(context, size: 13),
                ),
                const SizedBox(height: 10),
                QPrimaryButton(
                  label: working
                      ? context.accountLabel('جارٍ التنفيذ…')
                      : context.accountLabel('حفظ الآن'),
                  icon: Icons.sync,
                  onTap: working || account.token == null
                      ? null
                      : () => _run(() async {
                          await account.sync();
                          await widget.controller.sync();
                          await widget.activity.sync();
                        }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          QCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.accountLabel('النسخ الاحتياطي والاستعادة'),
                  style: qText(context, size: 19, weight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  context.accountLabel(
                    'احتفظ بنسخة من محفوظاتك وتقدمك لاستعادتها لاحقًا. احفظ الملف في مكان خاص لأنه غير مشفّر.',
                  ),
                  style: qText(context, size: 13),
                ),
                const SizedBox(height: 14),
                QPrimaryButton(
                  label: context.accountLabel('أخذ نسخة احتياطية'),
                  icon: Icons.backup_outlined,
                  onTap: working ? null : _export,
                ),
                OutlinedButton.icon(
                  onPressed: working ? null : _import,
                  icon: const Icon(Icons.restore),
                  label: Text(context.accountLabel('اختيار نسخة للاستعادة')),
                ),
              ],
            ),
          ),
          if (account.profile != null && !account.sessionExpired) ...[
            const SizedBox(height: 14),
            QCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: working ? null : _edit,
                    icon: const Icon(Icons.person_outline),
                    label: Text(context.accountLabel('تعديل الملف الشخصي')),
                  ),
                  if (HaqFacebookAccount.configured &&
                      account.facebookAvailable &&
                      account.profile?['facebook_linked'] != true)
                    TextButton(
                      onPressed: working
                          ? null
                          : () => _run(() async {
                              final credential =
                                  await HaqFacebookAccount.credential(
                                    account.dio,
                                    fresh: true,
                                  );
                              if (credential != null) {
                                await account.facebook(
                                  credential.token,
                                  nonce: credential.nonce,
                                  link: true,
                                );
                              }
                            }),
                      child: Text(
                        context.tr(
                          'requested.facebookLink',
                          fallback: 'ربط حساب Facebook',
                        ),
                      ),
                    ),
                  if (HaqGoogleAccount.configured &&
                      account.googleAvailable &&
                      account.profile?['google_linked'] != true)
                    TextButton(
                      onPressed: working ? null : _link,
                      child: Text(context.accountLabel('ربط حساب Google')),
                    ),
                  TextButton(
                    onPressed: working ? null : _delete,
                    child: Text(
                      context.accountLabel('حذف حساب حق'),
                      style: TextStyle(
                        color: AppPalette.of(context).dark
                            ? const Color(0xFFFFAAAA)
                            : const Color(0xFFAB3838),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (working)
            Padding(
              padding: EdgeInsets.all(12),
              child: Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                context.accountLabel(message!),
                style: qText(context, size: 13),
              ),
            ),
        ],
      ),
    ),
  );
}
