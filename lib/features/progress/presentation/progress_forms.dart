part of 'progress_page.dart';

class _HabitForm extends StatefulWidget {
  const _HabitForm({required this.c, this.value});
  final ProgressController c;
  final ReligiousHabit? value;
  @override
  State<_HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<_HabitForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.value?.title ?? '');
  late final _target = TextEditingController(
    text: '${widget.value?.target ?? 1}',
  );
  late Set<int> _days = widget.value?.weekdays.toSet() ?? {1, 2, 3, 4, 5, 6, 7};
  late String _icon = widget.value?.icon ?? 'book';
  late bool _enabled = widget.value?.enabled ?? true;
  bool _busy = false;
  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy ||
        !widget.c.available ||
        !_form.currentState!.validate() ||
        _days.isEmpty) {
      return;
    }
    setState(() => _busy = true);
    final old = widget.value;
    final target = _positive(_target.text)!;
    final value = ReligiousHabit(
      id: old?.id ?? operationId(),
      title: _title.text.trim(),
      weekdays: _days.toList()..sort(),
      target: target,
      enabled: _enabled,
      icon: _icon,
      epoch: old == null || old.target != target
          ? operationId()
          : old.activeEpoch,
    );
    await widget.c.saveHabit(value);
    if (!mounted) return;
    setState(() => _busy = false);
    if (widget.c.available && widget.c.error == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) => _ProgressShell(
      c: widget.c,
      title: widget.value == null
          ? context.progressLabel('إضافة عادة')
          : context.progressLabel('تعديل العادة'),
      subtitle: context.progressLabel('خطوة تناسب يومك'),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _panel(
                context,
                Column(
                  children: [
                    Icon(
                      _habitIcon(_icon),
                      size: 38,
                      color: appAccent(context, const Color(0xFF2A8C82)),
                    ),
                    TextFormField(
                      key: const ValueKey('habit-title'),
                      controller: _title,
                      textDirection: contentTextDirection(_title.text),
                      onChanged: (_) => setState(() {}),
                      maxLength: 160,
                      decoration: InputDecoration(
                        labelText: context.progressLabel('اسم العادة'),
                      ),
                      validator: (v) => v!.trim().isEmpty
                          ? context.progressLabel('اكتب اسم العادة')
                          : null,
                    ),
                    TextFormField(
                      key: const ValueKey('habit-target'),
                      controller: _target,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.progressLabel('الهدف اليومي'),
                      ),
                      validator: (v) => _positive(v!) == null
                          ? context.progressLabel('اختر عددًا من 1 إلى 1000000')
                          : null,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final n in [1, 2, 3, 5, 10, 33, 100])
                          ActionChip(
                            label: Text(_progressNumber(context, n)),
                            onPressed: () =>
                                setState(() => _target.text = '$n'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _panel(
                context,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.progressLabel('التكرار'),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: Text(context.progressLabel('كل يوم')),
                          onPressed: () =>
                              setState(() => _days = {1, 2, 3, 4, 5, 6, 7}),
                        ),
                        ActionChip(
                          label: Text(context.progressLabel('أيام العمل')),
                          onPressed: () =>
                              setState(() => _days = {7, 1, 2, 3, 4}),
                        ),
                        ActionChip(
                          label: Text(context.progressLabel('نهاية الأسبوع')),
                          onPressed: () => setState(() => _days = {5, 6}),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final day in [7, 1, 2, 3, 4, 5, 6])
                          FilterChip(
                            label: Text(context.progressLabel(_weekday(day))),
                            selected: _days.contains(day),
                            onSelected: (_) => setState(() {
                              if (_days.contains(day)) {
                                if (_days.length > 1) _days.remove(day);
                              } else {
                                _days.add(day);
                              }
                            }),
                          ),
                      ],
                    ),
                    Text(
                      context.progressLabel(
                        'يمكن تخصيص الأيام مباشرة. أيام العمل الافتراضية من الأحد إلى الخميس.',
                      ),
                    ),
                  ],
                ),
              ),
              _panel(
                context,
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final icon in ReligiousHabit.habitIcons)
                      ChoiceChip(
                        avatar: Icon(_habitIcon(icon)),
                        label: Text(context.progressLabel(_iconName(icon))),
                        selected: _icon == icon,
                        onSelected: (_) => setState(() => _icon = icon),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                title: Text(context.progressLabel('العادة مفعّلة')),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              if (widget.value != null)
                Text(
                  context.progressLabel(
                    'تغيير الهدف يبدأ دورة جديدة لعدّ هذه العادة ويحفظ السجل السابق.',
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy
                      ? context.progressLabel('جارٍ الحفظ…')
                      : context.progressLabel('حفظ العادة'),
                ),
              ),
              if (widget.value != null)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (await _confirm(
                            context,
                            context.progressLabel('حذف العادة؟'),
                            context.progressLabel(
                              'ستُزال من القائمة ويبقى سجل النشاط محفوظًا.',
                            ),
                          )) {
                            await widget.c.deleteHabit(widget.value!);
                            if (context.mounted &&
                                widget.c.available &&
                                widget.c.error == null) {
                              Navigator.pop(context);
                            }
                          }
                        },
                  child: Text(context.progressLabel('حذف العادة')),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

int? _positive(String text) {
  const eastern = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    text = text.replaceAll(eastern[i], '$i').replaceAll(persian[i], '$i');
  }
  final n = int.tryParse(text.trim());
  return n != null && n >= 1 && n <= 1000000 ? n : null;
}

String _iconName(String icon) => const {
  'book': 'كتاب',
  'beads': 'مسبحة',
  'moon': 'قمر',
  'sun': 'شمس',
  'heart': 'قلب',
  'water': 'ماء',
  'learn': 'تعلم',
  'give': 'عطاء',
  'prayer': 'صلاة',
  'activity': 'نشاط',
  'sleep': 'نوم',
  'read': 'قراءة',
}[icon]!;
