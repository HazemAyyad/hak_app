import '../../../core/localization/app_localization.dart';
import 'package:flutter/material.dart';
import '../data/prayer_controller.dart';
import '../../settings/data/app_settings.dart';

class HijriCorrectionControl extends StatefulWidget {
  const HijriCorrectionControl({super.key, required this.controller});
  final PrayerController controller;
  @override
  State<HijriCorrectionControl> createState() => _HijriCorrectionControlState();
}

class _HijriCorrectionControlState extends State<HijriCorrectionControl> {
  bool _busy = false;
  Future<void> _change(int value) async {
    if (_busy) return;
    final owner = widget.controller.scope;
    final settings = AppSettings(widget.controller.preferences, owner);
    setState(() => _busy = true);
    try {
      await settings.set('correctHijri', true);
      await settings.set('hijriOffset', value.clamp(-3, 3));
      await settings.flush();
      if (owner == widget.controller.scope) widget.controller.reloadBackup();
    } finally {
      settings.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings(
      widget.controller.preferences,
      widget.controller.scope,
    );
    final value = settings.number('hijriOffset', 0);
    settings.dispose();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        context.tr(
          'requested.hijriCorrection',
          fallback: 'تصحيح التاريخ الهجري',
        ),
      ),
      subtitle: Text(
        context.tr(
          'requested.hijriHelp',
          fallback: 'تقديم أو تأخير التاريخ حتى ثلاثة أيام',
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.tr(
              'requested.previousDay',
              fallback: 'اليوم السابق',
            ),
            onPressed: _busy || value <= -3 ? null : () => _change(value - 1),
            icon: const Icon(Icons.remove),
          ),
          Text('$value', key: const ValueKey('prayer-hijri-correction')),
          IconButton(
            tooltip: context.tr('requested.nextDay', fallback: 'اليوم التالي'),
            onPressed: _busy || value >= 3 ? null : () => _change(value + 1),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
