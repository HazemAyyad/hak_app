import 'package:flutter/material.dart';
import '../../association/presentation/association_labels.dart';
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
    if (!_email.text.contains('@')) return;
    if (_sent &&
        (_otp.text.trim().length != 6 ||
            _password.text.length < 10 ||
            _password.text != _confirmation.text)) {
      setState(
        () => _message = tr(
          'تحقق من الرمز وكلمة المرور وتأكيدها',
          'Check the code, password, and confirmation',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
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
          data: {'email': _email.text.trim()},
        );
        if (mounted) setState(() => _sent = true);
      } else {
        await widget.session.dio.post(
          '/account/beneficiary-reset',
          data: {
            'email': _email.text.trim(),
            'otp': _otp.text.trim(),
            'password': _password.text,
            'password_confirmation': _confirmation.text,
          },
        );
        if (mounted) Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _message = tr(
            'تعذر تنفيذ الطلب. تحقق من البيانات وحاول لاحقاً.',
            'Unable to complete the request. Check the details and try again.',
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('استعادة حساب المستفيد', 'Recover beneficiary account')),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: _email,
          enabled: !_busy && !_sent,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: tr('البريد المسجل', 'Registered email'),
          ),
        ),
        if (_sent) ...[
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
            decoration: InputDecoration(
              labelText: tr('رمز التحقق', 'Verification code'),
            ),
          ),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: true,
            decoration: InputDecoration(
              labelText: tr('كلمة مرور جديدة', 'New password'),
            ),
          ),
          TextField(
            controller: _confirmation,
            enabled: !_busy,
            obscureText: true,
            decoration: InputDecoration(
              labelText: tr('تأكيد كلمة المرور', 'Confirm password'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_message != null) Text(_message!),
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
            onPressed: _busy ? null : () => setState(() => _sent = false),
            child: Text(
              tr(
                'تغيير البريد أو طلب رمز جديد',
                'Change email or request a new code',
              ),
            ),
          ),
        if (_busy) const LinearProgressIndicator(),
      ],
    ),
  );
}
