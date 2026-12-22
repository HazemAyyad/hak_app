import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../association/presentation/association_labels.dart';
import '../../association/presentation/association_permissions.dart';
import '../data/app_session.dart';

class BeneficiaryEnrollmentPage extends StatefulWidget {
  const BeneficiaryEnrollmentPage({super.key, required this.session});
  final AppSession session;
  @override
  State<BeneficiaryEnrollmentPage> createState() =>
      _BeneficiaryEnrollmentPageState();
}

class _BeneficiaryEnrollmentPageState extends State<BeneficiaryEnrollmentPage> {
  final _form = GlobalKey<FormState>();
  final _identity = TextEditingController(),
      _phone = TextEditingController(),
      _code = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController(),
      _confirmation = TextEditingController(),
      _otp = TextEditingController();
  bool _busy = false, _registered = false;
  bool? _emailOtp;
  String? _error;
  String tr(String ar, String en) =>
      associationEnglishSelected(context) ? en : ar;

  @override
  void initState() {
    super.initState();
    _capabilities();
  }

  Future<void> _capabilities() async {
    try {
      final result = await widget.session.dio.get(
        '/account/association-capabilities',
      );
      if (mounted)
        setState(
          () => _emailOtp = result.data['data']['email_otp_enabled'] == true,
        );
    } catch (_) {
      if (mounted)
        setState(
          () => _error = tr(
            'تعذر الاتصال بخدمة التسجيل',
            'Unable to reach registration service',
          ),
        );
    }
  }

  Map<String, dynamic> get _credentials => {
    'national_id': _identity.text.trim(),
    'phone': _phone.text.trim(),
    'code': _code.text.trim(),
    'email': _email.text.trim(),
  };

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ticket = await associationEligibilityTicket(widget.session);
      await widget.session.dio.post(
        '/account/beneficiary-enrollment/email-code',
        data: {..._credentials, if (ticket != null) 'location_ticket': ticket},
      );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'تم إرسال رمز التحقق إلى بريدك',
                'Verification code sent to your email',
              ),
            ),
          ),
        );
    } catch (_) {
      if (mounted)
        setState(
          () => _error = tr(
            'تعذر إرسال الرمز. تحقق من البيانات وحاول لاحقاً.',
            'Unable to send the code. Check your details and try again.',
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _identity,
      _phone,
      _code,
      _email,
      _password,
      _confirmation,
      _otp,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_registered) {
        final ticket = await associationEligibilityTicket(widget.session);
        await widget.session.dio.post(
          '/account/beneficiary-enrollment',
          data: {
            ..._credentials,
            if (ticket != null) 'location_ticket': ticket,
            'password': _password.text,
            'password_confirmation': _confirmation.text,
            if (_emailOtp == true) 'otp': _otp.text.trim(),
          },
        );
        _registered = true;
      }
      if (!mounted) return;
      final ok = await widget.session.login(_email.text, _password.text);
      if (!mounted) return;
      if (ok)
        Navigator.pop(context, true);
      else
        setState(
          () => _error = tr(
            'تم إنشاء الحساب. حاول تسجيل الدخول مرة أخرى.',
            'Your account was created. Try signing in again.',
          ),
        );
    } on DioException catch (error) {
      if (mounted)
        setState(
          () => _error = error.response?.statusCode == 503
              ? tr('الخدمة غير متاحة حالياً', 'Service currently unavailable')
              : tr(
                  'تعذر إنشاء الحساب. تحقق من الهوية والهاتف والكود والبريد مع الجمعية.',
                  'Unable to enroll. Verify your identity, phone, code and email with the association.',
                ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget field(
    TextEditingController controller,
    String label, {
    bool secret = false,
    TextInputType? keyboard,
    String? Function(String?)? validate,
  }) => TextFormField(
    enabled: !_busy && !_registered,
    controller: controller,
    obscureText: secret,
    keyboardType: keyboard,
    autocorrect: false,
    decoration: InputDecoration(labelText: label),
    validator:
        validate ??
        (value) => value == null || value.trim().isEmpty
            ? tr('مطلوب', 'Required')
            : null,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        tr('تسجيل مستفيد لأول مرة', 'First-time beneficiary registration'),
      ),
    ),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            tr(
              'استخدم رقم الهوية والهاتف المسجلين لدى الجمعية والكود الذي حصلت عليه من الموظف المخول.',
              'Use your existing national ID and phone number, together with the code issued by authorized staff.',
            ),
          ),
          field(
            _identity,
            tr('رقم الهوية', 'National ID'),
            keyboard: TextInputType.number,
          ),
          field(
            _phone,
            tr('رقم الهاتف المسجل', 'Registered phone'),
            keyboard: TextInputType.phone,
          ),
          field(_code, tr('كود التسجيل', 'Enrollment code')),
          field(
            _email,
            tr('البريد الإلكتروني', 'Email'),
            keyboard: TextInputType.emailAddress,
          ),
          if (_emailOtp == true) ...[
            OutlinedButton(
              onPressed: _busy || _registered ? null : _sendCode,
              child: Text(
                tr('إرسال رمز التحقق بالبريد', 'Send email verification code'),
              ),
            ),
            field(
              _otp,
              tr('رمز التحقق', 'Verification code'),
              keyboard: TextInputType.number,
            ),
          ],
          field(
            _password,
            tr('كلمة المرور الجديدة', 'New password'),
            secret: true,
            validate: (value) => value == null || value.length < 10
                ? tr('10 أحرف على الأقل', 'At least 10 characters')
                : null,
          ),
          field(
            _confirmation,
            tr('تأكيد كلمة المرور', 'Confirm password'),
            secret: true,
            validate: (value) => value != _password.text
                ? tr('كلمتا المرور غير متطابقتين', 'Passwords do not match')
                : null,
          ),
          const SizedBox(height: 16),
          if (_error != null) Text(_error!),
          FilledButton(
            onPressed: _busy || _emailOtp == null ? null : _register,
            child: Text(
              _registered
                  ? tr('تسجيل الدخول', 'Sign in')
                  : tr('إنشاء حساب المستفيد', 'Create beneficiary account'),
            ),
          ),
          if (_emailOtp == null && _error != null)
            TextButton(
              onPressed: _capabilities,
              child: Text(tr('إعادة المحاولة', 'Retry')),
            ),
          if (_busy) const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}
