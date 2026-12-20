import 'package:flutter/material.dart';

import 'association_labels.dart';

class AssociationSearchableSelect<T> extends FormField<T> {
  AssociationSearchableSelect({
    super.key,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?>? onChanged,
    super.initialValue,
    super.validator,
    InputDecoration decoration = const InputDecoration(),
    bool isExpanded = false,
  }) : super(
         enabled: onChanged != null && items.isNotEmpty,
         builder: (field) {
           final context = field.context;
           final enabled = onChanged != null && items.isNotEmpty;
           final selected = items
               .where((item) => item.value == field.value)
               .firstOrNull;
           return InkWell(
             onTap: !enabled
                 ? null
                 : () async {
                     final result = await showDialog<DropdownMenuItem<T>>(
                       context: context,
                       builder: (context) => _SelectDialog<T>(
                         items: items,
                         selected: field.value,
                       ),
                     );
                     if (result == null || !context.mounted) return;
                     field.didChange(result.value);
                     onChanged(result.value);
                   },
             borderRadius: BorderRadius.circular(8),
             child: InputDecorator(
               decoration: decoration.copyWith(
                 enabled: enabled,
                 errorText: field.errorText,
               ),
               isEmpty: selected == null,
               child: Row(
                 children: [
                   Expanded(child: selected?.child ?? const SizedBox.shrink()),
                   const Icon(Icons.arrow_drop_down),
                 ],
               ),
             ),
           );
         },
       );
  @override
  FormFieldState<T> createState() => _AssociationSearchableSelectState<T>();
}

class _AssociationSearchableSelectState<T> extends FormFieldState<T> {
  @override
  void didUpdateWidget(covariant AssociationSearchableSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue) {
      setValue(widget.initialValue);
    }
  }
}

class _SelectDialog<T> extends StatefulWidget {
  const _SelectDialog({required this.items, required this.selected});
  final List<DropdownMenuItem<T>> items;
  final T? selected;

  @override
  State<_SelectDialog<T>> createState() => _SelectDialogState<T>();
}

class _SelectDialogState<T> extends State<_SelectDialog<T>> {
  String _query = '';

  String _label(BuildContext context, DropdownMenuItem<T> item) {
    final child = item.child;
    if (child is Text) return child.data ?? child.textSpan?.toPlainText() ?? '';
    if (child is AssociationText) return associationText(context, child.data);
    return '${item.value ?? ''}';
  }

  String _normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[ًٌٍَُِّْـ]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .trim();

  @override
  Widget build(BuildContext context) {
    final english = associationEnglishSelected(context);
    final query = _normalize(_query);
    final items = widget.items
        .where(
          (item) =>
              _normalize(_label(context, item)).contains(query) ||
              _normalize('${item.value ?? ''}').contains(query),
        )
        .toList();
    return AlertDialog(
      title: Text(english ? 'Select an option' : 'اختر من القائمة'),
      content: SizedBox(
        width: 440,
        height: 360,
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: english ? 'Search' : 'بحث',
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(english ? 'No results' : 'لا توجد نتائج'),
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return ListTile(
                          enabled: item.enabled,
                          title: item.child,
                          selected: item.value == widget.selected,
                          trailing: item.value == widget.selected
                              ? const Icon(Icons.check)
                              : null,
                          onTap: item.enabled
                              ? () => Navigator.pop(context, item)
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class AssociationSearchableChecklist extends StatefulWidget {
  const AssociationSearchableChecklist({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final List<dynamic> options;
  final List<dynamic> selected;
  final ValueChanged<List<dynamic>>? onChanged;

  @override
  State<AssociationSearchableChecklist> createState() =>
      _AssociationSearchableChecklistState();
}

class _AssociationSearchableChecklistState
    extends State<AssociationSearchableChecklist> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final english = associationEnglishSelected(context);
    final needle = _query.toLowerCase().trim();
    final options = widget.options
        .where((option) => '$option'.toLowerCase().contains(needle))
        .toList();
    return Column(
      children: [
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: english ? 'Search' : 'بحث',
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(english ? 'No results' : 'لا توجد نتائج'),
          ),
        for (final option in options)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('$option'),
            value: widget.selected.contains(option),
            onChanged: widget.onChanged == null
                ? null
                : (checked) {
                    final selected = [...widget.selected];
                    if (checked == true) {
                      selected.add(option);
                    } else {
                      selected.remove(option);
                    }
                    widget.onChanged!(selected);
                  },
          ),
      ],
    );
  }
}
