import 'package:flutter/material.dart';
import 'association_labels.dart';

Future<void> showAssociationSweetAlert(
  BuildContext context,
  bool success,
  String message,
) async {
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
      final color = success
          ? Colors.green
          : Theme.of(context).colorScheme.error;
      return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 3),
                ),
                child: Icon(
                  success ? Icons.check_rounded : Icons.close_rounded,
                  color: color,
                  size: 46,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                success
                    ? (english ? 'Success' : 'تم بنجاح')
                    : (english ? 'Unable to continue' : 'تعذّر إكمال العملية'),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(english ? 'OK' : 'حسنًا'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
