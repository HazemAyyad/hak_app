import 'association_searchable_select.dart';
import 'association_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

Future<Map<String, dynamic>> associationDeviceLocation([
  BuildContext? context,
]) async {
  const channel = MethodChannel('com.haqfoundation.haq_app/prayer');
  final Map<String, dynamic>? raw;
  try {
    raw = await channel.invokeMapMethod<String, dynamic>('requestLocation');
  } on PlatformException catch (error) {
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        context != null &&
        context.mounted &&
        (error.code == 'denied' || error.code == 'disabled')) {
      final disabled = error.code == 'disabled';
      final open = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('إذن الموقع'),
          content: Text(
            disabled
                ? 'فعّل خدمات الموقع من إعدادات iPhone > الخصوصية والأمان > خدمات الموقع.'
                : 'اسمح لتطبيق حق بالوصول إلى الموقع أثناء الاستخدام من إعدادات التطبيق.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('فتح الإعدادات'),
            ),
          ],
        ),
      );
      if (open == true) await channel.invokeMethod<void>('settings');
    }
    rethrow;
  }
  if (raw == null) throw StateError('Location unavailable');
  final measured = DateTime.fromMillisecondsSinceEpoch(
    raw['measured'] as int,
    isUtc: true,
  );
  if (DateTime.now().toUtc().difference(measured).abs() >
      const Duration(minutes: 5)) {
    throw StateError('Stale location');
  }
  return {
    'latitude': raw['lat'],
    'longitude': raw['lng'],
    'accuracy': raw['accuracy'],
    'captured_at': measured.toIso8601String(),
  };
}

String associationFieldType(String value) =>
    const {
      'text': 'نص قصير',
      'textarea': 'نص طويل',
      'number': 'رقم',
      'date': 'تاريخ',
      'select': 'اختيار واحد',
      'multiselect': 'اختيارات متعددة',
      'image': 'صورة',
      'file': 'ملف',
      'location': 'موقع جغرافي',
    }[value] ??
    value;

class AssociationQuestions extends StatefulWidget {
  const AssociationQuestions({
    super.key,
    required this.fields,
    required this.answers,
    required this.onChanged,
    this.editable,
    this.enabled = true,
    this.upload,
    this.onError,
    this.onBusy,
    this.openAttachment,
  });
  final List<Map<String, dynamic>> fields;
  final Map<String, dynamic> answers;
  final void Function(String key, dynamic value) onChanged;
  final Set<String>? editable;
  final bool enabled;
  final Future<String?> Function(String field)? upload;
  final void Function(Object error)? onError;
  final void Function(bool busy)? onBusy;
  final void Function(String value)? openAttachment;
  @override
  State<AssociationQuestions> createState() => _AssociationQuestionsState();
}

class _AssociationQuestionsState extends State<AssociationQuestions> {
  final _busy = <String>{};
  Future<void> _location(String key) async {
    setState(() => _busy.add(key));
    try {
      var location = widget.answers[key] as Map?;
      if (location == null) {
        try {
          location = await associationDeviceLocation(context);
        } catch (_) {
          // The map can still be used without a device fix.
        }
      }
      if (!mounted) return;
      final latitude = double.tryParse('${location?['latitude']}');
      final longitude = double.tryParse('${location?['longitude']}');
      final initial = latitude == null || longitude == null
          ? null
          : LatLng(latitude, longitude);
      final selected = await Navigator.of(context).push<LatLng>(
        MaterialPageRoute(builder: (_) => _AssociationLocationPage(initial)),
      );
      if (mounted && selected != null) {
        widget.onChanged(key, {
          'latitude': selected.latitude,
          'longitude': selected.longitude,
        });
      }
    } catch (error) {
      if (mounted) widget.onError?.call(error);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _file(String key) async {
    setState(() => _busy.add(key));
    widget.onBusy?.call(true);
    try {
      final value = await widget.upload?.call(key);
      if (value != null && mounted) widget.onChanged(key, value);
    } catch (error) {
      if (mounted) widget.onError?.call(error);
    } finally {
      if (mounted) {
        setState(() => _busy.remove(key));
        widget.onBusy?.call(_busy.isNotEmpty);
      }
    }
  }

  Widget _question(Map<String, dynamic> field) {
    final key = field['key'] as String;
    final value = widget.answers[key];
    final enabled =
        widget.enabled &&
        (widget.editable == null || widget.editable!.contains(key)) &&
        !_busy.contains(key);
    final english = Localizations.localeOf(context).languageCode == 'en';
    final label =
        '${english && (field['label_en'] as String? ?? '').isNotEmpty ? field['label_en'] : field['label']}${field['required'] == true ? ' *' : ''}';
    String? required(dynamic value) =>
        enabled &&
            field['required'] == true &&
            (value == null || value == '' || value is List && value.isEmpty)
        ? 'هذا الحقل مطلوب'
        : null;
    switch (field['type']) {
      case 'select':
        return AssociationSearchableSelect<String>(
          initialValue: (field['options'] as List).contains(value)
              ? value as String
              : null,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          isExpanded: true,
          items: [
            for (final option in field['options'] as List)
              DropdownMenuItem(value: '$option', child: Text('$option')),
          ],
          onChanged: enabled ? (value) => widget.onChanged(key, value) : null,
          validator: required,
        );
      case 'multiselect':
        final selected = value is List ? [...value] : <dynamic>[];
        return FormField<List<dynamic>>(
          validator: (_) => required(widget.answers[key]),
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              AssociationSearchableChecklist(
                options: List<dynamic>.from(field['options'] as List),
                selected: selected,
                onChanged: enabled
                    ? (selection) {
                        widget.onChanged(key, selection);
                        state.didChange(selection);
                      }
                    : null,
              ),
              if (state.hasError)
                Text(
                  state.errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        );
      case 'date':
        return FormField<String>(
          validator: (_) => required(widget.answers[key]),
          builder: (state) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            subtitle: Text(value == null ? 'اختيار التاريخ' : '$value'),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: enabled
                ? () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse('$value') ?? DateTime.now(),
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (date != null && mounted) {
                      final text = date.toIso8601String().split('T').first;
                      widget.onChanged(key, text);
                      state.didChange(text);
                    }
                  }
                : null,
            isThreeLine: state.hasError,
          ),
        );
      case 'image':
      case 'file':
        return FormField<String>(
          validator: (_) => required(widget.answers[key]),
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              if (value != null)
                TextButton.icon(
                  onPressed: widget.openAttachment == null
                      ? null
                      : () => widget.openAttachment!('$value'),
                  icon: const Icon(Icons.attach_file),
                  label: const AssociationText('عرض المرفق المحفوظ'),
                ),
              if (_busy.contains(key))
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              if (enabled && widget.upload != null)
                OutlinedButton.icon(
                  onPressed: () => _file(key),
                  icon: const Icon(Icons.attach_file),
                  label: const AssociationText('اختيار مرفق'),
                ),
              if (state.hasError)
                Text(
                  state.errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        );
      case 'location':
        return FormField<Map>(
          validator: (_) => required(widget.answers[key]),
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              if (value is Map)
                Text('${value['latitude']}، ${value['longitude']}'),
              if (_busy.contains(key))
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              if (enabled)
                OutlinedButton.icon(
                  onPressed: () => _location(key),
                  icon: const Icon(Icons.my_location),
                  label: const AssociationText('اختيار الموقع على الخريطة'),
                ),
              if (state.hasError)
                Text(
                  state.errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        );
      default:
        return TextFormField(
          key: ValueKey('answer-$key'),
          initialValue: value == null ? '' : '$value',
          readOnly: !enabled,
          keyboardType: field['type'] == 'number'
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          minLines: field['type'] == 'textarea' ? 3 : 1,
          maxLines: field['type'] == 'textarea' ? 8 : 1,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          validator: (value) =>
              required(value) ??
              (enabled &&
                      field['type'] == 'number' &&
                      value != null &&
                      value.isNotEmpty &&
                      num.tryParse(value) == null
                  ? 'أدخل رقمًا صحيحًا'
                  : null),
          onChanged: (value) => widget.onChanged(
            key,
            field['type'] == 'number' ? num.tryParse(value) : value,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final field in widget.fields)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: _question(field),
        ),
    ],
  );
}

class _AssociationLocationPage extends StatefulWidget {
  const _AssociationLocationPage(this.initial);

  final LatLng? initial;

  @override
  State<_AssociationLocationPage> createState() =>
      _AssociationLocationPageState();
}

class _AssociationLocationPageState extends State<_AssociationLocationPage> {
  late LatLng? _selected = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const AssociationText('اختيار الموقع على الخريطة')),
    body: Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: widget.initial ?? const LatLng(28, 31),
            initialZoom: widget.initial == null ? 5 : 15,
            onTap: (_, point) => setState(() => _selected = point),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.haqfoundation.haq_app',
            ),
            MarkerLayer(
              markers: [
                if (_selected != null)
                  Marker(
                    point: _selected!,
                    alignment: Alignment.topCenter,
                    child: Icon(
                      Icons.location_on,
                      color: Theme.of(context).colorScheme.primary,
                      size: 40,
                    ),
                  ),
              ],
            ),
          ],
        ),
        const PositionedDirectional(
          bottom: 4,
          end: 4,
          child: Material(child: Text('© OpenStreetMap contributors')),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: _selected == null
              ? null
              : () => Navigator.pop(context, _selected),
          child: const AssociationText('تأكيد الموقع'),
        ),
      ),
    ),
  );
}
