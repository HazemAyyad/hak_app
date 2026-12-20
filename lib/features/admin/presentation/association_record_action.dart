import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'package:flutter/material.dart';

const associationActionLabels = {
  'request_correction': 'طلب تصحيح',
  'purge': 'حذف نهائي',
  'unblock': 'رفع منع الإرسال',
  'review': 'مراجعة',
  'reactivate': 'إعادة تفعيل',
  'complete': 'إتمام',
  'delete': 'حذف',
  'restore': 'استعادة',
  'invite': 'تسجيل دعوة حضور',
  'attend': 'تأكيد الحضور',
  'benefit': 'تأكيد الاستفادة',
  'confirm': 'تأكيد الاستلام',
  'revoke': 'فك ارتباط الجهاز',
};

Future<Map<String, dynamic>?> showAssociationRecordAction(
  BuildContext context, {
  required String action,
  required List<Map<String, dynamic>> fields,
  required Map<String, dynamic> record,
  String? explanation,
}) => showDialog<Map<String, dynamic>>(
  context: context,
  builder: (_) => _ActionDialog(
    action: action,
    fields: fields,
    record: record,
    explanation: explanation,
  ),
);

class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.action,
    required this.fields,
    required this.record,
    this.explanation,
  });
  final String action;
  final List<Map<String, dynamic>> fields;
  final Map<String, dynamic> record;
  final String? explanation;
  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  final _form = GlobalKey<FormState>();
  final _values = <String, dynamic>{};
  final _controllers = <String, TextEditingController>{};
  @override
  void initState() {
    super.initState();
    for (final field in widget.fields) {
      final key = field['key'] as String;
      final old = key == 'reason' ? null : widget.record[key];
      if (field['type'] == 'select') {
        _values[key] =
            (field['options'] as List? ?? []).any(
              (raw) => (raw as Map)['value'] == old,
            )
            ? old
            : null;
      } else {
        _controllers[key] = TextEditingController(
          text: old == null ? '' : '$old',
        );
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      associationText(
        context,
        associationActionLabels[widget.action] ?? widget.action,
      ),
    ),
    content: SizedBox(
      width: 430,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.explanation != null) ...[
                Text(widget.explanation!),
                const SizedBox(height: 16),
              ],
              if (widget.action == 'reactivate')
                const AssociationText('سيُعاد التفعيل لمدة 24 ساعة من الآن.'),
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: field['type'] == 'select'
                      ? AssociationSearchableSelect<dynamic>(
                          key: ValueKey('action-${field['key']}'),
                          initialValue: _values[field['key']],
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: associationFieldLabel(context, field),
                          ),
                          items: [
                            for (final raw in field['options'] as List? ?? [])
                              DropdownMenuItem(
                                value: (raw as Map)['value'],
                                child: Text(
                                  associationFieldLabel(context, raw),
                                ),
                              ),
                          ],
                          validator: (value) =>
                              field['required'] == true && value == null
                              ? associationText(context, 'اختر القرار')
                              : null,
                          onChanged: (value) => setState(
                            () => _values[field['key'] as String] = value,
                          ),
                        )
                      : TextFormField(
                          key: ValueKey('action-${field['key']}'),
                          controller: _controllers[field['key']],
                          minLines: 2,
                          maxLines: 5,
                          maxLength: field['max_length'] as int? ?? 10000,
                          decoration: InputDecoration(
                            labelText: associationFieldLabel(context, field),
                          ),
                          validator: (value) {
                            final required =
                                field['required'] == true ||
                                field['key'] == 'reason' &&
                                    '${_values['status']}'.startsWith(
                                      'rejected',
                                    );
                            if (required && (value?.trim().isEmpty ?? true)) {
                              return associationText(
                                context,
                                'هذا الحقل مطلوب',
                              );
                            }
                            if (field['key'] == 'reason' &&
                                required &&
                                value!.trim().length < 3) {
                              return associationText(
                                context,
                                'أدخل سببًا أوضح',
                              );
                            }
                            return null;
                          },
                        ),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const AssociationText('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, {
              ..._values,
              for (final entry in _controllers.entries)
                entry.key: entry.value.text.trim(),
            });
          }
        },
        child: const AssociationText('تأكيد'),
      ),
    ],
  );
}
