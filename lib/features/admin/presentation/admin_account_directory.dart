import 'package:flutter/material.dart';
import '../../../core/localization/locale_formats.dart';
import '../../association/presentation/association_labels.dart';

const accountTypes = {
  '': 'كل المستخدمين',
  'religious': 'محتوى ديني',
  'association': 'جمعية',
  'association_and_religious': 'الجمعية والمحتوى الديني',
  'none': 'دون قسم مفعّل',
};

String accountTypeLabel(BuildContext context, Map row) => associationText(
  context,
  accountTypes[row['account_type']] ?? 'دون قسم مفعّل',
);

String accountDate(BuildContext context, Object? value) {
  final date = DateTime.tryParse('$value');
  if (date == null) return associationText(context, 'غير مسجّل');
  return LocaleFormats(
    associationEnglishSelected(context) ? 'en' : 'ar',
  ).gregorianDateTime(date.toLocal());
}

class AccountDirectoryFilters extends StatelessWidget {
  const AccountDirectoryFilters({
    super.key,
    required this.type,
    required this.status,
    required this.participation,
    required this.onChanged,
  });
  final String type, status, participation;
  final void Function(String filter, String value) onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final filter in [
          ('type', 'نوع الحساب', type, accountTypes),
          (
            'status',
            'حالة الحساب',
            status,
            {'': 'كل الحالات', 'active': 'مفعّل', 'inactive': 'غير مفعّل'},
          ),
          (
            'participation',
            'المشاركة المجتمعية',
            participation,
            {
              '': 'كل حالات المشاركة',
              'available': 'المشاركة متاحة',
              'suspended': 'المشاركة موقوفة',
            },
          ),
        ])
          SizedBox(
            width: constraints.maxWidth >= 720
                ? (constraints.maxWidth - 24) / 3
                : constraints.maxWidth,
            child: DropdownButtonFormField<String>(
              key: ValueKey('accounts-${filter.$1}-${filter.$3}'),
              initialValue: filter.$3,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: associationText(context, filter.$2),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final option in filter.$4.entries)
                  DropdownMenuItem(
                    value: option.key,
                    child: AssociationText(option.value),
                  ),
              ],
              onChanged: (value) => onChanged(filter.$1, value ?? ''),
            ),
          ),
      ],
    ),
  );
}

class AccountDirectoryOverview extends StatelessWidget {
  const AccountDirectoryOverview({super.key, required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final counts = data['counts'] as Map? ?? {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final type in accountTypes.entries)
              if (type.key != 'none' || (counts['none'] as num? ?? 0) > 0)
                Chip(
                  label: Text(
                    '${associationText(context, type.value)}: ${counts[type.key.isEmpty ? 'all' : type.key] ?? 0}',
                  ),
                ),
          ],
        ),
        Text(
          '${associationText(context, 'النتائج المطابقة')}: ${data['total'] ?? 0}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        const AssociationText(
          'الأعداد تشمل الحسابات المسجّلة، ولا تشمل الزوار دون حساب. آخر نشاط هو آخر استخدام مسجّل للتطبيق.',
        ),
      ],
    );
  }
}

class AccountDirectorySummary extends StatelessWidget {
  const AccountDirectorySummary({super.key, required this.row});
  final Map row;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(accountTypeLabel(context, row)),
            AssociationText(row['active'] == true ? 'مفعّل' : 'غير مفعّل'),
            if (row['religious_account_id'] != null)
              AssociationText(
                row['suspended'] == true ? 'المشاركة موقوفة' : 'المشاركة متاحة',
              ),
          ],
        ),
        if ('${row['email'] ?? ''}'.isNotEmpty)
          Text('${row['email']}', textDirection: TextDirection.ltr),
        if ('${row['phone'] ?? ''}'.isNotEmpty)
          Text('${row['phone']}', textDirection: TextDirection.ltr),
        Text(
          '${associationText(context, 'آخر نشاط مسجّل')}: ${accountDate(context, row['last_seen_at'])}',
        ),
      ],
    ),
  );
}

class AccountDirectoryDetails extends StatelessWidget {
  const AccountDirectoryDetails({super.key, required this.row});
  final Map row;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final field in [
        ('رقم الحساب', '${row['id']}'),
        ('نوع الحساب', accountTypeLabel(context, row)),
        ('البريد الإلكتروني', '${row['email'] ?? ''}'),
        if (row['association_email'] != row['email'])
          ('بريد حساب الجمعية', '${row['association_email'] ?? ''}'),
        ('رقم الهاتف', '${row['phone'] ?? ''}'),
        ('تاريخ التسجيل في التطبيق', accountDate(context, row['created_at'])),
        ('آخر نشاط مسجّل', accountDate(context, row['last_seen_at'])),
        (
          'حالة الحساب',
          associationText(
            context,
            row['active'] == true ? 'مفعّل' : 'غير مفعّل',
          ),
        ),
        (
          'المشاركة المجتمعية',
          associationText(
            context,
            row['religious_account_id'] == null
                ? 'لا يوجد حساب محتوى ديني مرتبط'
                : row['suspended'] == true
                ? 'المشاركة موقوفة'
                : 'المشاركة متاحة',
          ),
        ),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AssociationText(
                field.$1,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              SelectableText(
                field.$2.isEmpty
                    ? associationText(context, 'غير مسجّل')
                    : field.$2,
              ),
            ],
          ),
        ),
    ],
  );
}
