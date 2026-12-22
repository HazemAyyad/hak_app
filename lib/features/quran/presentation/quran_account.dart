import '../../account/presentation/account_sign_out_button.dart';
import '../../../core/localization/ui_text.dart';
import '../../../core/localization/app_localization.dart';
import '../../../navigation/settings_header.dart';
import '../../account/data/app_session.dart';
import 'package:flutter/material.dart';
import '../data/quran_controller.dart';
import 'quran_widgets.dart';
import '../../account/data/google_account.dart';
import '../../account/data/facebook_account.dart';
import '../../account/presentation/profile_photo_editor.dart';
import '../../account/presentation/beneficiary_enrollment_page.dart';
import '../../account/presentation/beneficiary_recovery_page.dart';
import '../../account/presentation/association_apple_page.dart';
import '../../association/presentation/association_permissions.dart';

class QuranAccountPage extends StatefulWidget {
  const QuranAccountPage({
    super.key,
    required this.controller,
    this.details,
    this.appSession,
  });
  final QuranController controller;
  final Widget? details;
  final AppSession? appSession;
  @override
  State<QuranAccountPage> createState() => _QuranAccountPageState();
}

class _QuranAccountPageState extends State<QuranAccountPage>
    with WidgetsBindingObserver {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController();
  bool register = false, mergeGuest = true, obscure = true;
  bool googleBusy = false;
  String? googleError;
  bool _associationEligible = false, _eligibilityChecking = false;
  bool _wasVerified = false;
  @override
  void initState() {
    super.initState();
    email.text = widget.controller.account.profile?['email'] as String? ?? '';
    widget.controller.account.capabilities();
    WidgetsBinding.instance.addObserver(this);
    _wasVerified = widget.appSession?.verified == true;
    widget.appSession?.addListener(_sessionChanged);
    _checkAssociationEligibility(requestPermission: true);
  }

  void _sessionChanged() {
    final verified = widget.appSession?.verified == true;
    if (_wasVerified && !verified) {
      _associationEligible = false;
      _checkAssociationEligibility();
    }
    _wasVerified = verified;
  }

  Future<void> _checkAssociationEligibility({
    bool requestPermission = false,
  }) async {
    final session = widget.appSession;
    if (session == null || session.verified || _eligibilityChecking) return;
    _eligibilityChecking = true;
    try {
      final result = await associationEligibility(
        session,
        requestPermission: requestPermission,
      );
      if (mounted)
        setState(() => _associationEligible = result['eligible'] == true);
    } catch (_) {
      if (mounted) setState(() => _associationEligible = false);
    } finally {
      _eligibilityChecking = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAssociationEligibility();
  }

  Future<void> _facebook() async {
    setState(() {
      googleBusy = true;
      googleError = null;
    });
    try {
      final credential = await HaqFacebookAccount.credential(
        widget.controller.account.dio,
      );
      if (credential != null && mounted) {
        await widget.controller.account.facebook(
          credential.token,
          nonce: credential.nonce,
          mergeGuest: mergeGuest,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => googleError =
              'تعذّر فتح Facebook. تحقق من إعدادات الدخول وحاول مجددًا.',
        );
      }
    } finally {
      if (mounted) setState(() => googleBusy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      googleBusy = true;
      googleError = null;
    });
    try {
      final token = await HaqGoogleAccount.token();
      if (token != null && mounted) {
        await widget.controller.account.google(token, mergeGuest: mergeGuest);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => googleError = context.accountLabel(
            'تعذّر فتح Google. تحقق من إعدادات الدخول وحاول مجددًا.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => googleBusy = false);
    }
  }

  Widget _providerButton({
    required String name,
    required String logo,
    required VoidCallback? onPressed,
  }) => Semantics(
    label: context.tr(
      'account.simple.providerSignIn',
      fallback: 'تسجيل الدخول باستخدام {provider}',
      args: {'provider': name},
    ),
    button: true,
    child: OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1F1F),
        side: const BorderSide(color: Color(0xFF747775)),
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: Image.asset(
        logo,
        width: 20,
        height: 20,
        excludeFromSemantics: true,
      ),
      label: Text(
        name,
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
  );

  Future<void> _recover() async {
    final address = TextEditingController(text: email.text),
        code = TextEditingController(),
        next = TextEditingController();
    final recoveryForm = GlobalKey<FormState>();
    String? notice;
    bool sent = false, working = false;
    final recoveryRoute = DialogRoute<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(context.accountLabel('استعادة كلمة المرور')),
          content: SingleChildScrollView(
            child: Form(
              key: recoveryForm,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: address,
                    enabled: !sent && !working,
                    autofillHints: const [AutofillHints.email],
                    validator: (value) =>
                        value != null &&
                            RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(value.trim())
                        ? null
                        : context.accountLabel('أدخل بريدًا إلكترونيًا صحيحًا'),
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: context.accountLabel('البريد الإلكتروني'),
                    ),
                  ),
                  if (sent) ...[
                    TextFormField(
                      controller: code,
                      enabled: !working,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? context.accountLabel('أدخل رمز الاستعادة من البريد')
                          : null,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: context.accountLabel(
                          'رمز الاستعادة من البريد',
                        ),
                      ),
                    ),
                    TextFormField(
                      controller: next,
                      enabled: !working,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: (value) => value == null || value.length < 10
                          ? context.accountLabel(
                              'كلمة مرور جديدة (10 أحرف على الأقل)',
                            )
                          : null,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: context.accountLabel(
                          'كلمة مرور جديدة (10 أحرف على الأقل)',
                        ),
                      ),
                    ),
                  ],
                  if (sent)
                    TextButton(
                      onPressed: working
                          ? null
                          : () => update(() {
                              sent = false;
                              notice = null;
                              code.clear();
                              next.clear();
                            }),
                      child: Text(
                        context.accountLabel('تغيير البريد أو طلب رمز جديد'),
                      ),
                    ),
                  if (notice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(context.accountLabel(notice!)),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: working ? null : () => Navigator.pop(ctx),
              child: Text(context.accountLabel('إغلاق')),
            ),
            FilledButton(
              onPressed: working
                  ? null
                  : () async {
                      if (!recoveryForm.currentState!.validate()) return;
                      FocusScope.of(ctx).unfocus();
                      final resetting = sent;
                      update(() => working = true);
                      final result = await widget.controller.account.recovery(
                        address.text,
                        code: sent ? code.text : null,
                        password: sent ? next.text : null,
                      );
                      if (!ctx.mounted) return;
                      update(() {
                        working = false;
                        notice = result ?? widget.controller.account.error;
                        if (result != null && !sent) sent = true;
                      });
                      if (result != null && resetting) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.accountLabel(result)),
                            ),
                          );
                        }
                      }
                    },
              child: Text(
                working
                    ? context.accountLabel('جارٍ الاتصال…')
                    : sent
                    ? context.accountLabel('تغيير كلمة المرور')
                    : context.accountLabel('إرسال رمز الاستعادة'),
              ),
            ),
          ],
        ),
      ),
    );
    await Navigator.of(context).push(recoveryRoute);
    await recoveryRoute.completed;
    address.dispose();
    code.dispose();
    next.dispose();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.appSession?.removeListener(_sessionChanged);
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller.account,
      widget.appSession,
    ]),
    builder: (context, _) {
      final account = widget.controller.account;
      final appSession = widget.appSession;
      final creating = register && !account.sessionExpired;
      final unifiedLogin =
          appSession != null && !creating && !account.sessionExpired;
      final busy = account.busy || appSession?.busy == true;
      final socialAvailable =
          (HaqGoogleAccount.configured && account.googleAvailable) ||
          (HaqFacebookAccount.configured && account.facebookAvailable);
      return ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          SettingsHeader(
            title: context.tr('account.simple.title', fallback: 'حسابي'),
            subtitle: context.tr(
              'account.simple.subtitle',
              fallback: 'محفوظاتك وتقدمك معك',
            ),
            icon: Icons.account_circle_outlined,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: QCard(
              padding: const EdgeInsets.all(10),
              child: account.profile != null && !account.sessionExpired
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ProfilePhotoEditor(account: account),
                        Text(
                          account.profile!['name'] as String,
                          textAlign: TextAlign.center,
                          style: qText(context, size: 21),
                        ),
                        Text(
                          account.profile!['email'] as String,
                          textAlign: TextAlign.center,
                          style: qText(context, size: 13),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              account.syncing
                                  ? Icons.sync
                                  : Icons.account_circle_outlined,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                account.syncing
                                    ? context.tr(
                                        'account.simple.saving',
                                        fallback: 'جارٍ حفظ تغييراتك…',
                                      )
                                    : account.ledger.pending.isNotEmpty
                                    ? context.tr(
                                        'account.simple.waiting',
                                        fallback: 'تغييرات بانتظار الحفظ',
                                      )
                                    : context.tr(
                                        'account.simple.connected',
                                        fallback: 'متصل بحسابك',
                                      ),
                                style: qText(context, size: 13),
                              ),
                            ),
                          ],
                        ),
                        AccountSignOutButton(
                          onPressed: account.busy ? null : account.logout,
                        ),
                      ],
                    )
                  : appSession?.profile != null && account.profile == null
                  ? Column(
                      children: [
                        Text(
                          '${appSession!.profile!['name'] ?? ''}',
                          textAlign: TextAlign.center,
                          style: qText(
                            context,
                            size: 21,
                            weight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 16),
                        AccountSignOutButton(
                          onPressed: busy ? null : appSession.logout,
                        ),
                      ],
                    )
                  : Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            account.sessionExpired
                                ? context.accountLabel('تجديد جلسة الحساب')
                                : creating
                                ? context.accountLabel('إنشاء حساب')
                                : context.accountLabel('تسجيل الدخول'),
                            textAlign: TextAlign.center,
                            style: qText(
                              context,
                              size: 22,
                              weight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (appSession != null &&
                              _associationEligible &&
                              !creating &&
                              !account.sessionExpired &&
                              associationAppleSupported)
                            AssociationAppleSignInButton(
                              session: appSession,
                              mergeGuest: mergeGuest,
                            ),
                          if (account.sessionExpired)
                            Text(
                              context.accountLabel(
                                'بياناتك محفوظة. ادخل بنفس الحساب لاستكمال المزامنة، أو سجل الخروج للعودة للضيف.',
                              ),
                              style: qText(context, size: 13),
                            ),
                          Text(
                            context.tr(
                              'account.simple.loginHelp',
                              fallback: 'احفظ مفضلتك وتقدمك، وتابع من أي جهاز.',
                            ),
                            textAlign: TextAlign.center,
                            style: qText(context, size: 13),
                          ),
                          const SizedBox(height: 14),
                          ...[
                            if (creating)
                              TextFormField(
                                controller: name,
                                decoration: InputDecoration(
                                  labelText: context.accountLabel('الاسم'),
                                ),
                                maxLength: 100,
                                validator: (v) => v!.trim().isEmpty
                                    ? context.accountLabel('أدخل الاسم')
                                    : null,
                              ),
                            TextFormField(
                              controller: email,
                              textDirection: TextDirection.ltr,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: InputDecoration(
                                labelText: context.accountLabel(
                                  'البريد الإلكتروني',
                                ),
                              ),
                              validator: (v) =>
                                  RegExp(
                                    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                  ).hasMatch(v!.trim())
                                  ? null
                                  : context.accountLabel('أدخل بريدًا صحيحًا'),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: password,
                              obscureText: obscure,
                              textDirection: TextDirection.ltr,
                              autofillHints: [
                                creating
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              decoration: InputDecoration(
                                labelText: context.tr(
                                  'account.simple.password',
                                  fallback: 'كلمة مرور حق',
                                ),
                                suffixIcon: IconButton(
                                  onPressed: () =>
                                      setState(() => obscure = !obscure),
                                  icon: Icon(
                                    obscure
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                ),
                              ),
                              validator: (v) => v!.length < (creating ? 10 : 1)
                                  ? (creating
                                        ? context.accountLabel(
                                            'استخدم 10 أحرف على الأقل',
                                          )
                                        : context.accountLabel(
                                            'أدخل كلمة المرور',
                                          ))
                                  : null,
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: mergeGuest,
                              onChanged: busy
                                  ? null
                                  : (v) => setState(() => mergeGuest = v!),
                              title: Text(
                                context.tr(
                                  'account.simple.addLocal',
                                  fallback: 'أضف محفوظات هذا الجهاز إلى حسابي',
                                ),
                                style: qText(context, size: 13),
                              ),
                            ),
                            QPrimaryButton(
                              label: busy
                                  ? context.accountLabel('جارٍ الاتصال…')
                                  : creating
                                  ? context.accountLabel('إنشاء الحساب')
                                  : context.accountLabel('تسجيل الدخول'),
                              icon: Icons.login,
                              onTap: busy
                                  ? null
                                  : () async {
                                      if (!form.currentState!.validate()) {
                                        return;
                                      }
                                      if (unifiedLogin) {
                                        final ok = await appSession.login(
                                          email.text,
                                          password.text,
                                          mergeGuest: mergeGuest,
                                        );
                                        if (mounted && ok) password.clear();
                                      } else {
                                        await account.authenticate(
                                          register: creating,
                                          name: name.text,
                                          email: email.text,
                                          password: password.text,
                                          mergeGuest: mergeGuest,
                                        );
                                      }
                                    },
                            ),
                            TextButton(
                              onPressed: busy || account.sessionExpired
                                  ? null
                                  : () => setState(() => register = !register),
                              child: Text(
                                register
                                    ? context.accountLabel(
                                        'لديك حساب؟ تسجيل الدخول',
                                      )
                                    : context.accountLabel('إنشاء حساب جديد'),
                              ),
                            ),
                            if (unifiedLogin && _associationEligible)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              BeneficiaryEnrollmentPage(
                                                session: appSession,
                                              ),
                                        ),
                                      ),
                                child: Text(
                                  Localizations.localeOf(
                                            context,
                                          ).languageCode ==
                                          'ar'
                                      ? 'تسجيل مستفيد لأول مرة'
                                      : 'First-time beneficiary registration',
                                ),
                              ),
                            if (unifiedLogin && _associationEligible)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              BeneficiaryRecoveryPage(
                                                session: appSession,
                                              ),
                                        ),
                                      ),
                                child: Text(
                                  Localizations.localeOf(
                                            context,
                                          ).languageCode ==
                                          'ar'
                                      ? 'استعادة حساب المستفيد'
                                      : 'Recover beneficiary account',
                                ),
                              ),
                            if (account.recoveryAvailable)
                              TextButton(
                                onPressed: busy ? null : _recover,
                                child: Text(
                                  context.accountLabel('نسيت كلمة المرور؟'),
                                ),
                              ),
                          ],
                          if (socialAvailable) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Expanded(child: Divider()),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    context.tr(
                                      'account.simple.orContinue',
                                      fallback: 'أو تابع باستخدام',
                                    ),
                                    style: qText(context, size: 12),
                                  ),
                                ),
                                const Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              key: const ValueKey('account-social-buttons'),
                              children: [
                                if (HaqGoogleAccount.configured &&
                                    account.googleAvailable)
                                  Expanded(
                                    child: _providerButton(
                                      name: 'Google',
                                      logo:
                                          'assets/branding/google_sign_in.png',
                                      onPressed: busy || googleBusy
                                          ? null
                                          : _google,
                                    ),
                                  ),
                                if (HaqGoogleAccount.configured &&
                                    account.googleAvailable &&
                                    HaqFacebookAccount.configured &&
                                    account.facebookAvailable)
                                  const SizedBox(width: 12),
                                if (HaqFacebookAccount.configured &&
                                    account.facebookAvailable)
                                  Expanded(
                                    child: _providerButton(
                                      name: 'Facebook',
                                      logo:
                                          'assets/branding/facebook_sign_in.png',
                                      onPressed: busy || googleBusy
                                          ? null
                                          : _facebook,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (account.sessionExpired)
                            AccountSignOutButton(
                              onPressed: account.busy ? null : account.logout,
                            ),
                          Text(
                            context.tr(
                              'account.simple.guest',
                              fallback: 'يمكنك استخدام حق دون إنشاء حساب.',
                            ),
                            textAlign: TextAlign.center,
                            style: qText(context, size: 12),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          if (account.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                context.accountLabel(account.error!),
                style: qText(context, size: 13, color: const Color(0xFFAB3838)),
              ),
            ),
          if (appSession?.profile == null && appSession?.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                context.tr(
                  appSession!.error!,
                  fallback: appSession.error == 'account.ambiguousCredentials'
                      ? 'تعذّر تحديد الحساب. غيّر كلمة المرور لأحد الحسابين أو تواصل مع الدعم.'
                      : appSession.error ==
                            'account.beneficiaryEnrollmentRequired'
                      ? (Localizations.localeOf(context).languageCode == 'ar'
                            ? 'فعّل حساب المستفيد باستخدام كود التسجيل من الجمعية.'
                            : 'Activate your beneficiary account using the enrollment code from the association.')
                      : 'تعذّر تسجيل الدخول. تحقّق من البيانات وحاول مرة أخرى.',
                ),
                style: qText(context, size: 13, color: const Color(0xFFAB3838)),
              ),
            ),
          if (googleError != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                context.accountLabel(googleError!),
                style: qText(context, size: 13),
              ),
            ),
          if (widget.details != null) widget.details!,
        ],
      );
    },
  );
}
