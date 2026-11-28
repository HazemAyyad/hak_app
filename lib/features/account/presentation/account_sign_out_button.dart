import 'package:flutter/material.dart';
import '../../../core/localization/app_localization.dart';

class AccountSignOutButton extends StatelessWidget {
  const AccountSignOutButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.error,
        foregroundColor: Theme.of(context).colorScheme.onError,
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.logout, size: 20),
      label: Text(
        context.tr('account.simple.logout', fallback: 'تسجيل الخروج'),
      ),
    ),
  );
}
