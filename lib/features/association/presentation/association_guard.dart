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
      return allowed
          ? child!
          : Scaffold(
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
