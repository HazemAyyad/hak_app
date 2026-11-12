import 'package:flutter/material.dart';

import '../app_appearance.dart';
import '../core/localization/app_localization.dart';

class SettingsHeader extends StatelessWidget {
  const SettingsHeader({
    super.key,
    required this.title,
    required this.icon,
    this.subtitle,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 12, 4),
          child: Row(
            children: [
              IconButton(
                icon: const BackButtonIcon(),
                tooltip: context.tr('directory.back', fallback: 'رجوع'),
                color: palette.tealHeading,
                onPressed: onBack ?? () => Navigator.maybePop(context),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: palette.tealHeading,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        height: 1.2,
                      ),
                    ),
                    if (subtitle case final subtitle?)
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: palette.muted,
                          fontSize: 11,
                          height: 1.3,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.paleTeal,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SizedBox.square(
                    dimension: 34,
                    child: Icon(icon, color: palette.tealHeading, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
