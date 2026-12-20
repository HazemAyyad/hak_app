import '../../association/presentation/association_searchable_select.dart';
import '../../association/presentation/association_labels.dart';
import 'package:flutter/material.dart';
import '../data/association_repository.dart';
import 'association_records_page.dart';

class AssociationAudienceEditor extends StatelessWidget {
  const AssociationAudienceEditor({
    super.key,
    required this.repository,
    required this.forModule,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final AssociationRepository repository;
  final String forModule;
  final Map<String, dynamic> value;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final bool enabled;
  void _set(String key, dynamic input) {
    final next = {...value};
    if (input == null || input == '' || input is List && input.isEmpty) {
      next.remove(key);
    } else {
      next[key] = input;
    }
    onChanged(next);
  }

  Future<void> _pick(BuildContext context, String key, String module) async {
    final selected = List<int>.from(value[key] as List? ?? []);
    final rows = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AssociationLookupSheet(
        repository: repository,
        module: module,
        forModule: forModule,
        multiple: true,
        selected: selected,
      ),
    );
    if (rows != null) _set(key, [for (final row in rows) row['id']]);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const AssociationText('الفئات المستهدفة'),
        subtitle: Text(
          (value['category_ids'] as List? ?? []).isEmpty
              ? 'جميع الفئات ضمن نطاقك'
              : '${(value['category_ids'] as List).length} فئة محددة',
        ),
        trailing: const Icon(Icons.chevron_left),
        onTap: enabled
            ? () => _pick(context, 'category_ids', 'categories')
            : null,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const AssociationText('مستفيدون محددون'),
        subtitle: Text(
          (value['beneficiary_ids'] as List? ?? []).isEmpty
              ? 'حسب الفلاتر دون تحديد أشخاص'
              : '${(value['beneficiary_ids'] as List).length} مستفيد محدد',
        ),
        trailing: const Icon(Icons.people_outline),
        onTap: enabled
            ? () => _pick(context, 'beneficiary_ids', 'beneficiaries')
            : null,
      ),
      AssociationSearchableSelect<String>(
        initialValue: value['gender'] as String?,
        decoration: const InputDecoration(label: AssociationText("الجنس")),
        items: const [
          DropdownMenuItem(value: null, child: AssociationText('الجميع')),
          DropdownMenuItem(value: 'male', child: AssociationText('ذكر')),
          DropdownMenuItem(value: 'female', child: AssociationText('أنثى')),
        ],
        onChanged: enabled ? (input) => _set('gender', input) : null,
      ),
      TextFormField(
        initialValue: value['governorate'] as String? ?? '',
        enabled: enabled,
        decoration: const InputDecoration(
          label: AssociationText("المحافظة — فارغ للجميع"),
        ),
        onChanged: (input) => _set('governorate', input.trim()),
      ),
      TextFormField(
        initialValue: value['city'] as String? ?? '',
        enabled: enabled,
        decoration: const InputDecoration(
          label: AssociationText("المدينة — فارغ للجميع"),
        ),
        onChanged: (input) => _set('city', input.trim()),
      ),
      for (final entry in const {
        'age_min': 'العمر من',
        'age_max': 'العمر إلى',
      }.entries)
        TextFormField(
          initialValue: '${value[entry.key] ?? ''}',
          enabled: enabled,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: entry.value),
          validator: (input) =>
              input != null &&
                  input.isNotEmpty &&
                  (int.tryParse(input) == null ||
                      int.parse(input) < 0 ||
                      int.parse(input) > 150)
              ? 'أدخل عمرًا صحيحًا بين صفر و150'
              : null,
          onChanged: (input) => _set(entry.key, int.tryParse(input)),
        ),
      const SizedBox(height: 12),
      const AssociationText(
        'تُطبَّق الفلاتر معًا. يظل نطاق الصلاحيات هو الحد الأقصى للاستهداف.',
      ),
    ],
  );
}
