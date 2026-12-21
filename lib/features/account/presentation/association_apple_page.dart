import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../association/presentation/association_labels.dart';
import '../../association/presentation/association_sweet_alert.dart';
import '../data/app_session.dart';

bool get associationAppleSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

String _appleText(BuildContext context, String ar, String en) =>
    associationEnglishSelected(context) ? en : ar;

String _appleError(BuildContext context, Object error) {
  final body = error is DioException ? error.response?.data : null;
  final message = body is Map ? body['message'] : null;
  final validation = body is Map ? body['errors'] : null;
  if (validation is Map && validation['password'] != null) {
    return _appleText(
      context,
      'تحقّق من كلمة المرور الحالية.',
      'Check your current password.',
    );
  }
  return switch (message) {
    'apple_link_conflict' => _appleText(
      context,
      'حساب Apple مرتبط بحساب آخر.',
      'This Apple Account is linked elsewhere.',
    ),
    'apple_already_linked' => _appleText(
      context,
      'افصل حساب Apple الحالي أولًا.',
      'Unlink the current Apple Account first.',
    ),
    'apple_account_not_linked' => _appleText(
      context,
      'اربط حساب Apple من ملفك بعد تسجيل الدخول بالبريد.',
      'Sign in with email, then link Apple in your profile.',
    ),
    'apple_challenge_expired' ||
    'apple_invalid_identity' ||
    'apple_code_exchange_failed' => _appleText(
      context,
      'انتهت جلسة التحقق أو تعذّر تأكيدها. حاول مرة أخرى.',
      'The verification expired or could not be confirmed. Try again.',
    ),
    _ => _appleText(
      context,
      'تعذّر إكمال العملية مع Apple. حاول مرة أخرى.',
      'Unable to complete the Apple request. Try again.',
    ),
  };
}

class AssociationApplePage extends StatefulWidget {
  const AssociationApplePage({super.key, required this.session});
  final AppSession session;

  @override
  State<AssociationApplePage> createState() => _AssociationApplePageState();
}

class _AssociationApplePageState extends State<AssociationApplePage> {
  bool _busy = false;
  Map<String, dynamic>? _status;
  String? _error;

  String tr(String ar, String en) => _appleText(context, ar, en);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await widget.session.appleRequest(
        'GET',
        '',
        authenticated: true,
      );
      if (mounted)
        setState(() {
          _status = status;
          _error = null;
        });
    } catch (error) {
      if (mounted) setState(() => _error = _appleError(context, error));
    }
  }

  Future<String?> _password(bool unlink) async {
    var password = '';
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: Icon(unlink ? Icons.link_off : Icons.link),
        title: Text(
          unlink
              ? tr('فصل حساب Apple؟', 'Unlink Apple Account?')
              : tr('ربط حساب Apple؟', 'Link Apple Account?'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              unlink
                  ? tr(
                      'أكّد كلمة مرورك حتى يبقى الدخول بالبريد متاحًا لك.',
                      'Confirm your password to keep email sign-in available.',
                    )
                  : tr(
                      'أكّد كلمة مرور حساب الجمعية الحالي.',
                      'Confirm your current association password.',
                    ),
            ),
            TextField(
              onChanged: (value) => password = value,
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(
                labelText: tr('كلمة المرور الحالية', 'Current password'),
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (password.isNotEmpty) Navigator.pop(dialog, password);
            },
            child: Text(
              unlink ? tr('فصل الحساب', 'Unlink') : tr('متابعة', 'Continue'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _manage(bool unlink) async {
    if (_busy) return;
    final owner = widget.session.profile?['id'];
    final password = await _password(unlink);
    if (password == null || !mounted || widget.session.profile?['id'] != owner)
      return;
    setState(() => _busy = true);
    try {
      if (unlink) {
        await widget.session.appleRequest(
          'DELETE',
          '',
          authenticated: true,
          payload: {'password': password},
        );
      } else {
        final challenge = await widget.session.appleRequest(
          'POST',
          '/link-challenge',
          authenticated: true,
          payload: {'password': password},
        );
        final nonce = challenge['nonce'] as String;
        final credential = await SignInWithApple.getAppleIDCredential(
          scopes: const [],
          nonce: nonce,
        );
        if (!mounted || widget.session.profile?['id'] != owner) return;
        await widget.session.appleRequest(
          'POST',
          '/link',
          authenticated: true,
          payload: {
            'password': password,
            'code': credential.authorizationCode,
            'nonce': nonce,
          },
        );
      }
      if (!mounted) return;
      setState(() => _status = {...?_status, 'linked': !unlink});
      await showAssociationSweetAlert(
        context,
        true,
        unlink
            ? tr('تم فصل حساب Apple.', 'Apple Account unlinked.')
            : tr('تم ربط حساب Apple.', 'Apple Account linked.'),
      );
    } on SignInWithAppleAuthorizationException catch (error) {
      if (!mounted) return;
      if (error.code == AuthorizationErrorCode.canceled) {
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(tr('تم إلغاء الربط', 'Linking canceled')),
            content: Text(
              tr(
                'حسابك لدى الجمعية كما هو.',
                'Your association account is unchanged.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(tr('حسنًا', 'OK')),
              ),
            ],
          ),
        );
      } else {
        await showAssociationSweetAlert(
          context,
          false,
          _appleError(context, error),
        );
      }
    } catch (error) {
      if (mounted)
        await showAssociationSweetAlert(
          context,
          false,
          _appleError(context, error),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final linked = _status?['linked'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(tr('طرق تسجيل الدخول', 'Sign-in methods'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(tr('البريد الإلكتروني', 'Email')),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.apple),
                    title: Text(tr('حساب Apple', 'Apple Account')),
                    subtitle: _status == null
                        ? null
                        : Text(
                            linked
                                ? tr('مرتبط', 'Linked')
                                : tr('غير مرتبط', 'Not linked'),
                          ),
                  ),
                  if (_error != null)
                    OutlinedButton(
                      onPressed: _load,
                      child: Text(tr('إعادة المحاولة', 'Retry')),
                    ),
                  if (_error != null) Text(_error!),
                  if (_status != null && _status!['enabled'] != true)
                    Text(
                      tr(
                        'خدمة Apple غير مفعّلة حاليًا.',
                        'Apple sign-in is currently unavailable.',
                      ),
                    ),
                  if (_status?['enabled'] == true)
                    FilledButton(
                      onPressed: _busy ? null : () => _manage(linked),
                      child: Text(
                        linked
                            ? tr('فصل حساب Apple', 'Unlink Apple Account')
                            : tr('ربط حساب Apple', 'Link Apple Account'),
                      ),
                    ),
                  if (_busy || (_status == null && _error == null))
                    const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AssociationAppleSignInButton extends StatefulWidget {
  const AssociationAppleSignInButton({
    super.key,
    required this.session,
    required this.mergeGuest,
  });
  final AppSession session;
  final bool mergeGuest;

  @override
  State<AssociationAppleSignInButton> createState() =>
      _AssociationAppleSignInButtonState();
}

class _AssociationAppleSignInButtonState
    extends State<AssociationAppleSignInButton> {
  bool _enabled = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!associationAppleSupported) return;
    try {
      final status = await widget.session.appleRequest('GET', '/capabilities');
      if (mounted) setState(() => _enabled = status['enabled'] == true);
    } catch (_) {
      // Email sign-in remains available with older servers.
    }
  }

  Future<void> _signIn() async {
    if (_busy || widget.session.busy) return;
    setState(() => _busy = true);
    try {
      final challenge = await widget.session.appleRequest('POST', '/challenge');
      final nonce = challenge['nonce'] as String;
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [],
        nonce: nonce,
      );
      if (!mounted) return;
      await widget.session.loginWithApple(
        credential.authorizationCode,
        nonce,
        mergeGuest: widget.mergeGuest,
      );
    } on SignInWithAppleAuthorizationException catch (error) {
      if (mounted && error.code != AuthorizationErrorCode.canceled) {
        await showAssociationSweetAlert(
          context,
          false,
          _appleError(context, error),
        );
      }
    } catch (error) {
      if (mounted)
        await showAssociationSweetAlert(
          context,
          false,
          _appleError(context, error),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => !_enabled
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _busy
              ? const Center(child: CircularProgressIndicator())
              : SignInWithAppleButton(onPressed: _signIn),
        );
}
