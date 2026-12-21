import 'association_labels.dart';
import 'package:flutter/material.dart';
import '../../account/data/app_session.dart';

class AssociationGuard extends StatelessWidget {
  const AssociationGuard({
    super.key,
    required this.session,
    required this.account,
    required this.child,
    this.admin = false,
    this.requireAssociation = true,
  });
  final AppSession session;
  final String account;
  final Widget child;
  final bool admin;
  final bool requireAssociation;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    child: child,
    builder: (context, child) {
      final allowed =
          '${session.profile?['id']}' == account &&
          (admin
              ? session.admin && session.can('association.enter')
              : session.verified &&
                    session.profile?['beneficiary_location_required'] != true &&
                    (!requireAssociation ||
                        session.areas.contains('association')));
      if (allowed) {
        if (admin ||
            !session.areas.contains('association') ||
            context.dependOnInheritedWidgetOfExactType<_AssociationTheme>() !=
                null)
          return child!;
        final base = Theme.of(context);
        final dark = base.brightness == Brightness.dark;
        final colors = ColorScheme.fromSeed(
          seedColor: const Color(0xff124934),
          brightness: base.brightness,
          surface: dark ? null : const Color(0xfffaf8f2),
          primary: dark ? null : const Color(0xff124934),
        );
        final text = base.textTheme.apply(fontSizeFactor: .90);
        return _AssociationTheme(
          child: Theme(
            data: base.copyWith(
              colorScheme: colors,
              textTheme: text,
              scaffoldBackgroundColor: colors.surface,
              listTileTheme: base.listTileTheme.copyWith(
                dense: true,
                minTileHeight: 48,
                minVerticalPadding: 5,
                visualDensity: const VisualDensity(vertical: -1),
                iconColor: colors.primary,
              ),
              appBarTheme: base.appBarTheme.copyWith(
                backgroundColor: const Color(0xff124934),
                foregroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                toolbarHeight: 54,
                titleTextStyle: text.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              inputDecorationTheme: base.inputDecorationTheme.copyWith(
                isDense: true,
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  14,
                  12,
                  14,
                  12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              cardTheme: base.cardTheme.copyWith(
                color: colors.surfaceContainerLowest,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.outlineVariant),
                ),
              ),
            ),
            child: child!,
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(title: const AssociationText('الجمعية')),
        body: const Center(
          child: AssociationText(
            'انتهى الوصول لهذه الجلسة. أعد التحقق من حسابك.',
          ),
        ),
      );
    },
  );
}

class _AssociationTheme extends InheritedTheme {
  const _AssociationTheme({required super.child});

  @override
  Widget wrap(BuildContext context, Widget child) =>
      _AssociationTheme(child: child);

  @override
  bool updateShouldNotify(_AssociationTheme oldWidget) => false;
}
