import '../../../core/localization/app_localization.dart';
import 'package:flutter/material.dart';
import '../../adhkar/data/personal_adhkar.dart';
import '../../adhkar/data/adhkar_repository.dart';
import '../../religious_activity/data/activity_models.dart';
import '../../religious_activity/data/activity_controller.dart';
import '../../sharing/share_card.dart';
import '../data/religious_controller.dart';

class PersonalRuqyaPanel extends StatefulWidget {
  const PersonalRuqyaPanel({
    super.key,
    required this.controller,
    required this.category,
    required this.title,
  });
  final ReligiousController controller;
  final String category, title;
  @override
  State<PersonalRuqyaPanel> createState() => _PersonalRuqyaPanelState();
}

class _PersonalRuqyaPanelState extends State<PersonalRuqyaPanel> {
  ReligiousActivityController? _activity;
  PersonalDhikrGroup? _group;
  List<PersonalDhikr> _items = [];
  String? _error;
  String? _owner;
  BuildContext? _dialog;
  int _generation = 0;
  String get _id => adhkarIdentity('personal-ruqya:${widget.category}');
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation++;
    _activity?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_owner != _activity?.scope) {
      final dialog = _dialog;
      if (dialog != null &&
          dialog.mounted &&
          ModalRoute.of(dialog)?.isCurrent == true)
        Navigator.pop(dialog);
      _dialog = null;
      if (mounted)
        setState(() {
          _items = [];
          _group = null;
        });
    }
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final activity = await widget.controller.activity;
      if (!mounted || generation != _generation) return;
      if (_activity != activity) {
        _activity?.removeListener(_changed);
        _activity = activity..addListener(_changed);
      }
      final scope = activity.scope;
      _owner = scope;
      final records = await activity.store.entities(scope);
      if (!mounted || generation != _generation || activity.scope != scope)
        return;
      final group = records
          .whereType<PersonalDhikrGroup>()
          .where((g) => g.id == _id)
          .firstOrNull;
      setState(() {
        _group = group;
        _items = records
            .whereType<PersonalDhikr>()
            .where((d) => group?.itemIds.contains(d.key) == true)
            .toList();
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر تحميل أدعيتك الشخصية');
    }
  }

  Future<void> _edit([PersonalDhikr? item]) async {
    final activity = _activity;
    if (activity == null) return;
    final scope = activity.scope;
    var text = item?.text ?? '';
    var source = item?.source ?? '';
    final form = GlobalKey<FormState>();
    bool busy = false;
    String? error;
    final editor = PersonalAdhkar(activity);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        _dialog = dialogContext;
        return StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: Text(
              item == null ? 'إضافة دعاء إلى ${widget.title}' : 'تعديل دعائك',
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        initialValue: text,
                        onChanged: (value) => text = value,
                        minLines: 3,
                        maxLines: 8,
                        maxLength: 10000,
                        decoration: const InputDecoration(
                          labelText: 'نص الدعاء',
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'اكتب الدعاء'
                            : null,
                      ),
                      TextFormField(
                        initialValue: source,
                        onChanged: (value) => source = value,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'المصدر أو الملاحظة (اختياري)',
                        ),
                      ),
                      if (error != null)
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        update(() => busy = true);
                        try {
                          if (activity.scope != scope)
                            throw StateError('Account changed');
                          await editor.saveDhikr(
                            id: item?.id,
                            text: text,
                            target: '1',
                            source: source,
                            addToGroup: item == null
                                ? _group ??
                                      PersonalDhikrGroup(
                                        id: _id,
                                        title: 'أدعيتي — ${widget.title}',
                                      )
                                : null,
                          );
                          if (dialogContext.mounted)
                            Navigator.pop(dialogContext);
                        } catch (_) {
                          if (dialogContext.mounted)
                            update(() {
                              busy = false;
                              error =
                                  'تعذّر الحفظ أو تغيّر الحساب؛ أعد المحاولة';
                            });
                        }
                      },
                child: const Text('حفظ'),
              ),
            ],
          ),
        );
      },
    );
    _dialog = null;
    await _load();
  }

  Future<void> _delete(PersonalDhikr item) async {
    final activity = _activity!;
    final scope = activity.scope;
    final editor = PersonalAdhkar(activity);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          context.tr('requested.deleteDua', fallback: 'حذف الدعاء الشخصي؟'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (yes == true && activity.scope == scope) {
      try {
        await editor.deleteDhikr(item.id);
        await _load();
      } catch (_) {
        if (mounted) setState(() => _error = 'تعذّر الحذف؛ أعد المحاولة');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        key: ValueKey('add-personal-ruqya-${widget.category}'),
        onPressed: _activity == null ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(
          context.tr('requested.addDua', fallback: 'إضافة دعاء شخصي'),
        ),
      ),
      if (_error != null) Text(_error!),
      for (final item in _items)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr('requested.personalDua', fallback: 'دعاء شخصي'),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  item.text,
                  style: const TextStyle(fontSize: 21, height: 1.7),
                ),
                if (item.source.isNotEmpty) Text(item.source),
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'تعديل',
                      onPressed: () => _edit(item),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'حذف',
                      onPressed: () => _delete(item),
                      icon: const Icon(Icons.delete_outline),
                    ),
                    IconButton(
                      tooltip: 'مشاركة',
                      onPressed: () => chooseContentShare(
                        context,
                        ShareCardContent.adhkar(
                          item.text,
                          heading: context.tr(
                            'sharing.fromSection',
                            fallback: 'من قسم {section}',
                            args: {'section': widget.title},
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
