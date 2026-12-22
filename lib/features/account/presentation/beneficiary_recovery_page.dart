import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import '../../association/presentation/association_labels.dart';
import '../../association/presentation/association_sweet_alert.dart';
import '../../association/presentation/association_permissions.dart';
import '../data/app_session.dart';

class BeneficiaryRecoveryPage extends StatefulWidget {
  const BeneficiaryRecoveryPage({super.key, required this.session});
  final AppSession session;
  @override
  State<BeneficiaryRecoveryPage> createState() =>
      _BeneficiaryRecoveryPageState();
}

class _BeneficiaryRecoveryPageState extends State<BeneficiaryRecoveryPage> {
  final _email = TextEditingController(),
      _otp = TextEditingController(),
      _password = TextEditingController(),
      _confirmation = TextEditingController();
  bool _sent = false, _busy = false;
  bool _showPassword = false;
  String? _message;
  String tr(String ar, String en) =>
      associationEnglishSelected(context) ? en : ar;
  @override
  void dispose() {
    for (final controller in [_email, _otp, _password, _confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_email.text.contains('@')) {
      setState(
        () => _message = tr(
          'أدخل بريدًا إلكترونيًا صالحًا.',
          'Enter a valid email address.',
        ),
      );
      return;
    }
    if (_sent &&
        (_otp.text.trim().length != 6 ||
            _password.text.length < 10 ||
            _password.text != _confirmation.text)) {
      setState(
        () => _message = tr(
          _password.text != _confirmation.text
              ? 'كلمتا المرور غير متطابقتين.'
              : 'أدخل الرمز المكوّن من 6 أرقام وكلمة مرور من 10 أحرف على الأقل.',
          _password.text != _confirmation.text
              ? 'The passwords do not match.'
              : 'Enter the six-digit code and a password of at least 10 characters.',
        ),
      );
      return;
    }
    if (!_sent) {
      final confirmed = await confirmAssociationAction(
        context,
        title: tr('إرسال رمز التحقق؟', 'Send verification code?'),
        message: tr(
          'سيُرسل الرمز إلى البريد الذي أدخلته.',
          'The code will be sent to the email you entered.',
        ),
        confirmLabel: tr('إرسال', 'Send'),
        cancelLabel: tr('رجوع', 'Back'),
        icon: Icons.mail_outline,
      );
      if (!mounted || !confirmed) return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final ticket = await associationEligibilityTicket(widget.session);
      if (!_sent) {
        final capabilities = await widget.session.dio.get(
          '/account/association-capabilities',
        );
        if (capabilities.data['data']['email_otp_enabled'] != true) {
          if (mounted)
            setState(
              () => _message = tr(
                'استعادة الحساب بالبريد غير مفعلة حالياً. تواصل مع الجمعية.',
                'Email recovery is currently unavailable. Contact the association.',
              ),
            );
          return;
        }
        await widget.session.dio.post(
          '/account/beneficiary-recovery',
          data: {
            'email': _email.text.trim(),
            if (ticket != null) 'location_ticket': ticket,
          },
        );
        if (mounted) setState(() => _sent = true);
      } else {
        await widget.session.dio.post(
          '/account/beneficiary-reset',
          data: {
            'email': _email.text.trim(),
            if (ticket != null) 'location_ticket': ticket,
            'otp': _otp.text.trim(),
            'password': _password.text,
            'password_confirmation': _confirmation.text,
          },
        );
        if (!mounted) return;
        await showAssociationSweetAlert(
          context,
          true,
          tr('تم تحديث كلمة المرور.', 'Your password has been updated.'),
          actionLabel: tr('تسجيل الدخول', 'Sign in'),
        );
        if (mounted) Navigator.pop(context, true);
      }
    } on DioException catch (error) {
      if (!mounted) return;
      final message = switch (error.response?.statusCode) {
        429 => tr(
          'محاولات كثيرة. حاول مرة أخرى لاحقًا.',
          'Too many attempts. Try again later.',
        ),
        422 when _sent => tr(
          'الرمز غير صحيح أو انتهت صلاحيته. تحقق منه أو اطلب رمزًا جديدًا.',
          'The code is invalid or expired. Check the code or request a new one.',
        ),
        null => tr(
          'تعذّر الاتصال. تحقق من الإنترنت وحاول مرة أخرى.',
          'Check your internet connection and try again.',
        ),
        _ => tr(
          'تعذّر إكمال الطلب. حاول مرة أخرى.',
          'Unable to complete the request. Try again.',
        ),
      };
      setState(() => _message = message);
      await showAssociationSweetAlert(context, false, message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: const Color(0xff124934),
      foregroundColor: Colors.white,
      title: Text(tr('استعادة حساب المستفيد', 'Recover beneficiary account')),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.lock_reset, size: 48, color: Color(0xff367d56)),
        const SizedBox(height: 16),
        Text(
          _sent
              ? tr('أدخل رمز التحقق', 'Enter the verification code')
              : tr(
                  'أدخل بريدك الإلكتروني المسجّل لدى الجمعية.',
                  'Enter your email registered with the association.',
                ),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _email,
          enabled: !_busy && !_sent,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(
            labelText: tr('البريد المسجل', 'Registered email'),
          ),
        ),
        if (_sent) ...[
          const SizedBox(height: 12),
          Text(
            tr(
              'إن كان البريد مرتبطاً بحساب، سيصلك رمز التحقق.',
              'If the email belongs to an account, a verification code will be sent.',
            ),
          ),
          TextField(
            controller: _otp,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            decoration: InputDecoration(
              labelText: tr('رمز التحقق', 'Verification code'),
            ),
          ),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: !_showPassword,
            decoration: InputDecoration(
              labelText: tr('كلمة مرور جديدة', 'New password'),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _showPassword = !_showPassword),
                tooltip: _showPassword
                    ? tr('إخفاء كلمة المرور', 'Hide password')
                    : tr('إظهار كلمة المرور', 'Show password'),
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmation,
            enabled: !_busy,
            obscureText: !_showPassword,
            decoration: InputDecoration(
              labelText: tr('تأكيد كلمة المرور', 'Confirm password'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_message != null)
          Text(
            _message!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(
            _sent
                ? tr('تغيير كلمة المرور', 'Reset password')
                : tr('إرسال الرمز', 'Send code'),
          ),
        ),
        if (_sent)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _sent = false;
                    _message = null;
                    _otp.clear();
                    _password.clear();
                    _confirmation.clear();
                  }),
            child: Text(
              tr(
                'تغيير البريد أو طلب رمز جديد',
                'Change email or request a new code',
              ),
            ),
          ),
        if (_busy) const Center(child: CircularProgressIndicator()),
      ],
    ),
  );
}
