import 'package:flutter/material.dart';
import '../../association/presentation/association_labels.dart';
import '../data/association_repository.dart';
import 'admin_workspace_page.dart' show workspaceError;

class AssociationCopyPreference extends StatefulWidget {
  const AssociationCopyPreference({
    super.key,
    required this.repository,
    required this.enabled,
    required this.onChanged,
  });
  final AssociationRepository repository;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  @override
  State<AssociationCopyPreference> createState() =>
      _AssociationCopyPreferenceState();
}

class _AssociationCopyPreferenceState extends State<AssociationCopyPreference> {
  bool? _value;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.repository.session.adminRequest(
        'GET',
        'association/preferences',
      );
      if (!mounted || !widget.repository.current) return;
      setState(() => _value = data['copy_sent_text'] == true);
      widget.onChanged(_value!);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _save(bool value) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final data = await widget.repository.session.adminRequest(
        'PUT',
        'association/preferences',
        data: {'copy_sent_text': value},
      );
      if (!mounted || !widget.repository.current) return;
      setState(() => _value = data['copy_sent_text'] == true);
      widget.onChanged(_value!);
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          associationEnglishSelected(context)
              ? 'Copy message after sending'
              : 'نسخ نص الرسالة بعد الإرسال',
        ),
        value: _value ?? false,
        onChanged: !widget.enabled || _saving || _value == null ? null : _save,
      ),
      if (_error != null) Text(_error!),
    ],
  );
}
