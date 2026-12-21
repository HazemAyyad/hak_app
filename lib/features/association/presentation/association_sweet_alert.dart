import 'package:flutter/material.dart';
import 'association_labels.dart';

Future<T?> showAssociationActionSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext) content,
  required List<Widget> Function(BuildContext) actions,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(sheet).textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            const SizedBox(height: 12),
            content(sheet),
            const SizedBox(height: 16),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              overflowSpacing: 8,
              children: actions(sheet),
            ),
          ],
        ),
      ),
    ),
  ),
);

Future<bool> confirmAssociationAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  IconData icon = Icons.help_outline,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialog) {
          final theme = Theme.of(dialog);
          return AlertDialog(
            icon: CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              child: Icon(icon),
            ),
            title: Text(title, textAlign: TextAlign.center),
            content: Text(message, textAlign: TextAlign.center),
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(cancelLabel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(confirmLabel),
              ),
            ],
          );
        },
      ) ??
      false;
}

Future<void> showAssociationSweetAlert(
  BuildContext context,
  bool success,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  bool pending = false,
}) async {
  if (!context.mounted) return;
  final english = associationEnglishSelected(context);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: success ? 'Success' : 'Error',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (_, animation, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
      child: child,
    ),
    pageBuilder: (context, _, __) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final color = pending
          ? (dark ? const Color(0xffffcb73) : const Color(0xff81500b))
          : success
          ? (dark ? const Color(0xff9ee5a1) : const Color(0xff145b34))
          : Theme.of(context).colorScheme.error;
      return Dialog(
        backgroundColor: dark
            ? Theme.of(context).colorScheme.surface
            : const Color(0xfffaf8f2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: .12),
                ),
                child: Icon(
                  pending
                      ? Icons.sync_rounded
                      : success
                      ? Icons.check_rounded
                      : Icons.error_outline_rounded,
                  color: color,
                  size: 46,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                pending
                    ? (english ? 'Waiting to sync' : 'حُفظ بانتظار المزامنة')
                    : success
                    ? (english ? 'Success' : 'تم بنجاح')
                    : (english ? 'Unable to continue' : 'تعذّر إكمال العملية'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(context);
                    onAction?.call();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: pending
                        ? null
                        : success
                        ? const Color(0xff124934)
                        : Theme.of(context).colorScheme.error,
                    foregroundColor: pending ? null : Colors.white,
                  ),
                  child: Text(actionLabel ?? (english ? 'OK' : 'حسنًا')),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
