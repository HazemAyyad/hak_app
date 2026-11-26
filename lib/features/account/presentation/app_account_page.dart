import 'package:flutter/material.dart';
import '../../../core/localization/app_localization.dart';
import '../data/app_session.dart';
import '../data/google_account.dart';
import '../data/facebook_account.dart';

class LinkAccountPage extends StatefulWidget {
  const LinkAccountPage({super.key, required this.session});
  final AppSession session;
  @override
  State<LinkAccountPage> createState() => _LinkAccountPageState();
}

class _LinkAccountPageState extends State<LinkAccountPage> {
  final _email = TextEditingController(), _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _currentPassword.dispose();
    super.dispose();
  }

  bool get _usesSocial =>
      widget.session.religious.profile?['password_enabled'] == false;
  bool get _usesGoogle =>
      widget.session.areas.contains('religious') &&
      widget.session.religious.profile?['password_enabled'] == false &&
      widget.session.religious.profile?['google_linked'] == true;

  Future<void> _link() async {
    if (!_form.currentState!.validate()) return;
    final areas = widget.session.areas;
    if (areas.length != 1) return;
    FacebookCredential? facebook;
    if (_usesSocial && !_usesGoogle) {
      facebook = await HaqFacebookAccount.credential(
        widget.session.religious.dio,
        fresh: true,
      );
      if (!mounted || facebook == null) return;
    }
    String? google;
    if (_usesGoogle) {
      google = await HaqGoogleAccount.token(fresh: true);
      if (!mounted || google == null) return;
    }
    final ok = await widget.session.link(
      areas.single == 'association' ? 'religious' : 'association',
      _email.text,
      _password.text,
      _currentPassword.text,
      currentGoogleToken: google,
      currentFacebookToken: facebook?.token,
      currentFacebookNonce: facebook?.nonce,
    );
    if (!mounted) return;
    _password.clear();
    _currentPassword.clear();
    if (ok && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(context.tr('account.title'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(context.tr('account.linkHelp')),
            const SizedBox(height: 12),
            if (!_usesSocial)
              TextFormField(
                controller: _currentPassword,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: context.tr('account.currentPassword'),
                ),
                validator: (value) => (value ?? '').isNotEmpty
                    ? null
                    : context.tr('account.currentPassword'),
              ),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.username],
              decoration: InputDecoration(
                labelText: context.tr('account.otherEmail'),
              ),
              validator: (value) => (value ?? '').contains('@')
                  ? null
                  : context.tr('account.email'),
            ),
            TextFormField(
              controller: _password,
              obscureText: true,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: context.tr('account.otherPassword'),
              ),
              onFieldSubmitted: (_) {
                if (!widget.session.busy) _link();
              },
              validator: (value) => (value ?? '').isNotEmpty
                  ? null
                  : context.tr('account.password'),
            ),
            if (widget.session.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  context.tr(widget.session.error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: widget.session.busy ? null : _link,
              child: Text(
                context.tr(
                  widget.session.busy ? 'common.loading' : 'account.link',
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
