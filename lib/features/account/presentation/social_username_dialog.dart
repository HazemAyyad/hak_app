import 'package:flutter/material.dart';

import '../../../core/localization/ui_text.dart';

/// Owns the field until the dialog's closing transition has finished.
class SocialUsernameDialog extends StatefulWidget {
  const SocialUsernameDialog({super.key, required this.title});

  final String title;

  @override
  State<SocialUsernameDialog> createState() => _SocialUsernameDialogState();
}

class _SocialUsernameDialogState extends State<SocialUsernameDialog> {
  final username = TextEditingController();

  @override
  void dispose() {
    username.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: username,
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(
        labelText: context.accountLabel('اسم مستخدم للحساب الجديد'),
        helperText: context.accountLabel(
          '7–30 حرفًا إنجليزيًا أو رقمًا، يبدأ بحرف',
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.accountLabel('إلغاء')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, username.text.trim()),
        child: Text(context.accountLabel('متابعة')),
      ),
    ],
  );
}
