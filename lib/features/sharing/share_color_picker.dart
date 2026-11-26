import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_appearance.dart';
import '../../core/localization/app_localization.dart';

Future<Color?> chooseShareColor(
  BuildContext context, {
  required Color initial,
  required String title,
}) => showModalBottomSheet<Color>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ShareColorPicker(initial: initial, title: title),
);

class _ShareColorPicker extends StatefulWidget {
  const _ShareColorPicker({required this.initial, required this.title});
  final Color initial;
  final String title;
  @override
  State<_ShareColorPicker> createState() => _ShareColorPickerState();
}

class _ShareColorPickerState extends State<_ShareColorPicker> {
  late HSVColor hsv = HSVColor.fromColor(widget.initial);
  late final hex = TextEditingController(text: _hex(widget.initial));
  bool valid = true;

  String _hex(Color color) => (color.toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0')
      .toUpperCase();

  void _select(Color color) => setState(() {
    hsv = HSVColor.fromColor(color);
    hex.text = _hex(color);
    valid = true;
  });

  void _setHsv(HSVColor value) => setState(() {
    hsv = value;
    hex.text = _hex(value.toColor());
    valid = true;
  });

  Widget _slider(String key, double value, ValueChanged<double> change) => Row(
    children: [
      SizedBox(width: 80, child: Text(context.tr(key))),
      Expanded(
        child: Slider(value: value, onChanged: change),
      ),
    ],
  );

  @override
  void dispose() {
    hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = hsv.toColor();
    final selected = color.toARGB32();
    final colors = <Color>[
      for (final value in AppColor.values) value.seed,
      Colors.white,
      const Color(0xFFFFF9EF),
      Colors.black,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Text(context.tr('sharing.appColors')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final swatch in colors)
                  Semantics(
                    label: '#${_hex(swatch)}',
                    selected: selected == swatch.toARGB32(),
                    button: true,
                    child: InkWell(
                      key: ValueKey('share-swatch-${_hex(swatch)}'),
                      onTap: () => _select(swatch),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                        child: selected == swatch.toARGB32()
                            ? Icon(
                                Icons.check,
                                color: swatch.computeLuminance() > .4
                                    ? Colors.black
                                    : Colors.white,
                                size: 22,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(context.tr('sharing.customColor')),
            const SizedBox(height: 8),
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
            _slider(
              'sharing.hue',
              hsv.hue / 360,
              (value) => _setHsv(hsv.withHue(value * 360)),
            ),
            _slider(
              'sharing.saturation',
              hsv.saturation,
              (value) => _setHsv(hsv.withSaturation(value)),
            ),
            _slider(
              'sharing.brightness',
              hsv.value,
              (value) => _setHsv(hsv.withValue(value)),
            ),
            TextField(
              key: const ValueKey('share-color-hex'),
              controller: hex,
              textDirection: TextDirection.ltr,
              maxLength: 6,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
              ],
              decoration: InputDecoration(
                labelText: context.tr('sharing.hexColor'),
                prefixText: '#',
                errorText: valid ? null : context.tr('sharing.invalidColor'),
                counterText: '',
              ),
              onChanged: (value) => setState(() {
                valid = value.length == 6;
                if (valid) {
                  hsv = HSVColor.fromColor(
                    Color(0xFF000000 | int.parse(value, radix: 16)),
                  );
                }
              }),
            ),
            const SizedBox(height: 14),
            FilledButton(
              key: const ValueKey('share-color-apply'),
              onPressed: valid
                  ? () => Navigator.pop(context, hsv.toColor())
                  : null,
              child: Text(context.tr('sharing.applyColor')),
            ),
          ],
        ),
      ),
    );
  }
}
