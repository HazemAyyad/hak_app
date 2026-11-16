part of 'prayer_page.dart';

class PrayerSettingsPage extends StatefulWidget {
  const PrayerSettingsPage({
    super.key,
    required this.controller,
    this.initialLocationChoice,
  });
  final String? initialLocationChoice;
  final PrayerController controller;
  @override
  State<PrayerSettingsPage> createState() => _PrayerSettingsPageState();
}

class _PrayerSettingsPageState extends State<PrayerSettingsPage> {
  final _form = GlobalKey<FormState>();
  final _label = TextEditingController(),
      _lat = TextEditingController(),
      _lng = TextEditingController(),
      _fajrAngle = TextEditingController(),
      _ishaAngle = TextEditingController(),
      _ishaInterval = TextEditingController();
  late PrayerConfig _draft;
  late String _scope;
  String _zone = 'Etc/UTC';
  bool _saving = false;
  BuildContext? _dialog;
  @override
  void initState() {
    super.initState();
    _scope = widget.controller.scope;
    _fill();
    widget.controller.addListener(_account);
    if (widget.initialLocationChoice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.initialLocationChoice == 'device') {
          unawaited(_locate(closeOnSuccess: true));
        } else {
          unawaited(_pickLocation(map: false, saveImmediately: true));
        }
      });
    }
  }

  void _fill() {
    _draft = widget.controller.config;
    _fajrAngle.text = _draft.customFajrAngle.toString();
    _ishaAngle.text = _draft.customIshaAngle.toString();
    _ishaInterval.text = _draft.customIshaInterval.toString();
    final place = _draft.location;
    _label.text = place?.label ?? '';
    _lat.text = place?.latitude.toString() ?? '';
    _lng.text = place?.longitude.toString() ?? '';
    _zone = place?.zone ?? 'Etc/UTC';
  }

  void _account() {
    if (_scope != widget.controller.scope) {
      _scope = widget.controller.scope;
      if (_dialog case final dialog?) {
        if (dialog.mounted && ModalRoute.of(dialog)?.isCurrent == true) {
          Navigator.pop(dialog);
        }
        _dialog = null;
      }
      if (mounted) setState(_fill);
    }
  }

  Future<void> _locate({bool closeOnSuccess = false}) async {
    final owner = _scope;
    await widget.controller.locate();
    if (!mounted || owner != _scope || widget.controller.error != null) return;
    final place = widget.controller.config.location;
    if (place == null) return;
    setState(() => _fillPlace(place));
    if (closeOnSuccess && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  void _fillPlace(PrayerLocation place) {
    _draft = _draft.copyWith(location: place);
    _label.text = place.label;
    _lat.text = place.latitude.toString();
    _lng.text = place.longitude.toString();
    _zone = place.zone;
  }

  Future<void> _pickLocation({
    required bool map,
    bool saveImmediately = false,
  }) async {
    final owner = _scope;
    final place = await Navigator.push<PrayerLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => PrayerLocationPicker(
          controller: widget.controller,
          initial: _draft.location,
          showMap: map,
        ),
      ),
    );
    if (!mounted || owner != _scope || place == null) return;
    setState(() => _fillPlace(place));
    if (saveImmediately) {
      final saved = await widget.controller.save(
        widget.controller.config.copyWith(location: place),
      );
      if (saved &&
          mounted &&
          owner == _scope &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    }
  }

  Future<void> _pickZone() async {
    final owner = _scope;
    var filter = '';
    final zones = tz.timeZoneDatabase.locations.keys.toList()..sort();
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        _dialog = context;
        return StatefulBuilder(
          builder: (context, setDialog) {
            final shown = zones
                .where((z) => z.toLowerCase().contains(filter.toLowerCase()))
                .toList();
            return AlertDialog(
              title: Text(context.prayerLabel('المنطقة الزمنية')),
              content: SizedBox(
                width: 420,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        labelText: context.prayerLabel('بحث مثل Asia/Hebron'),
                      ),
                      onChanged: (v) => setDialog(() => filter = v),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) => ListTile(
                          title: Text(
                            shown[i],
                            textDirection: TextDirection.ltr,
                          ),
                          onTap: () => Navigator.pop(context, shown[i]),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.prayerLabel('إلغاء')),
                ),
              ],
            );
          },
        );
      },
    );
    _dialog = null;
    if (mounted && result != null && owner == _scope) {
      setState(() => _zone = result);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_saving || !_form.currentState!.validate()) return;
    final fields = [_lat.text.trim(), _lng.text.trim(), _label.text.trim()];
    final hasLocation = fields.any((value) => value.isNotEmpty);
    if (hasLocation && fields.any((value) => value.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.prayerLabel(
              'ابحث عن مدينة أو اختر موقعك على الخريطة أولًا',
            ),
          ),
        ),
      );
      return;
    }
    final owner = _scope;
    setState(() => _saving = true);
    try {
      final place = hasLocation
          ? PrayerLocation(
              latitude: double.parse(_numericInput(_lat.text)),
              longitude: double.parse(_numericInput(_lng.text)),
              zone: _zone,
              label: _label.text.trim(),
            )
          : null;
      final old = widget.controller.config.location;
      final keepGps =
          old != null &&
          place != null &&
          old.latitude == place.latitude &&
          old.longitude == place.longitude &&
          old.zone == place.zone &&
          old.label == place.label;
      final custom = _draft.method == PrayerMethod.custom;
      final saved = await widget.controller.save(
        _draft.copyWith(
          location: keepGps ? old : place,
          clearLocation: !hasLocation,
          customFajrAngle: custom ? _angle(_fajrAngle.text) : null,
          customIshaAngle: custom ? _angle(_ishaAngle.text) : null,
          customIshaInterval: custom ? _minutes(_ishaInterval.text) : null,
        ),
      );
      if (mounted && owner == _scope && saved) {
        _draft = widget.controller.config;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.prayerLabel('حُفظت إعدادات الصلاة'))),
        );
      }
    } catch (_) {
      if (mounted && owner == _scope) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.prayerLabel('تحقق من الإحداثيات والمنطقة الزمنية'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _numericInput(String value) =>
      westernDigits(value.trim()).replaceAll(RegExp('[,٫]'), '.');

  double? _angle(String value) => double.tryParse(_numericInput(value));
  int? _minutes(String value) => int.tryParse(_numericInput(value));

  Future<void> _editOffset(PrayerName prayer) async {
    final owner = _scope;
    final form = GlobalKey<FormState>();
    var input = '${_draft.adjustments[prayer.name] ?? 0}';
    final value = await showDialog<int>(
      context: context,
      builder: (context) {
        _dialog = context;
        return AlertDialog(
          title: Text(prayer.displayLabel(context)),
          content: Form(
            key: form,
            child: TextFormField(
              autofocus: true,
              initialValue: input,
              onChanged: (value) => input = value,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: context.prayerLabel('تصحيح المواقيت بالدقائق'),
              ),
              validator: (value) {
                final minutes = _minutes(value ?? '');
                return minutes != null && PrayerConfig.validAdjustment(minutes)
                    ? null
                    : context.tr(
                        'prayer.invalidOffset',
                        args: {'max': PrayerConfig.maxAdjustmentMinutes},
                      );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.prayerLabel('إلغاء')),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, _minutes(input));
                }
              },
              child: Text(context.tr('prayer.applyOffset')),
            ),
          ],
        );
      },
    );
    _dialog = null;
    if (!mounted || _scope != owner || value == null) return;
    _setOffset(prayer, value);
  }

  void _setOffset(PrayerName prayer, int value) {
    setState(
      () => _draft = _draft.copyWith(
        adjustments: {
          ..._draft.adjustments,
          prayer.name: value.clamp(
            -PrayerConfig.maxAdjustmentMinutes,
            PrayerConfig.maxAdjustmentMinutes,
          ),
        },
      ),
    );
  }

  Widget _calculationField(
    TextEditingController controller,
    String label, {
    bool interval = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: !interval),
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(labelText: context.tr(label)),
      validator: (value) {
        final text = value ?? '';
        if (interval) {
          final minutes = _minutes(text);
          return minutes != null && minutes >= 0 && minutes <= 180
              ? null
              : context.tr('prayer.invalidIshaInterval');
        }
        final angle = _angle(text);
        return angle != null && validPrayerAngle(angle)
            ? null
            : context.tr('prayer.invalidAngle');
      },
    ),
  );

  @override
  void dispose() {
    widget.controller.removeListener(_account);
    _label.dispose();
    _lat.dispose();
    _lng.dispose();
    _fajrAngle.dispose();
    _ishaAngle.dispose();
    _ishaInterval.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppPalette.of(context).background,
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SettingsHeader(
                title: context.prayerLabel('الموقع وحساب المواقيت'),
                subtitle: context.prayerLabel('المدينة والدولة وطريقة الحساب'),
                icon: Icons.location_on_outlined,
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
              sliver: SliverToBoxAdapter(
                child: Form(
                  key: _form,
                  child: Column(
                    children: [
                      if (widget.controller.error case final error?)
                        _notice(context, error),
                      _panel(
                        context,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              context.prayerLabel('الموقع المعتمد'),
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (widget.controller.config.location
                                case final location?)
                              Text(
                                location.city != null &&
                                        location.country != null
                                    ? '${location.city}، ${location.country}'
                                    : location.label,
                                key: const ValueKey('saved-prayer-place'),
                                style: TextStyle(
                                  color: AppPalette.of(context).tealHeading,
                                ),
                              ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: widget.controller.locating || _saving
                                  ? null
                                  : _locate,
                              icon: widget.controller.locating
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      widget.controller.config.location == null
                                          ? Icons.my_location
                                          : Icons.refresh,
                                    ),
                              label: Text(
                                widget.controller.locating
                                    ? context.prayerLabel('جارٍ تحديد الموقع…')
                                    : widget.controller.config.location == null
                                    ? context.prayerLabel(
                                        'تحديد موقع الجهاز بإذن منك',
                                      )
                                    : context.prayerLabel('تحديث موقع الجهاز'),
                              ),
                            ),
                            if (widget.controller.locationErrorCode ==
                                    'denied' ||
                                widget.controller.locationErrorCode ==
                                    'disabled')
                              TextButton(
                                onPressed:
                                    widget.controller.locationErrorCode ==
                                            'disabled' &&
                                        defaultTargetPlatform ==
                                            TargetPlatform.android
                                    ? _locate
                                    : widget.controller.openSettings,
                                child: Text(
                                  context.tr('prayer.openLocationSettings'),
                                ),
                              ),
                            if (widget.controller.locationNotice
                                case final notice?)
                              Text(
                                notice,
                                style: TextStyle(
                                  color: AppPalette.of(context).tealHeading,
                                  fontSize: 12,
                                ),
                              ),
                            Text(
                              context.prayerLabel(
                                'لتسمية المدينة والدولة نستخدم خدمة الأماكن في نظام الجهاز. قد تحتاج إلى الإنترنت.',
                              ),
                              style: TextStyle(
                                color: AppPalette.of(context).muted,
                                fontSize: 11,
                              ),
                            ),
                            TextButton(
                              onPressed:
                                  widget.controller.locationErrorCode ==
                                          'disabled' &&
                                      defaultTargetPlatform ==
                                          TargetPlatform.android
                                  ? _locate
                                  : widget.controller.openSettings,
                              child: Text(
                                context.prayerLabel(
                                  'فتح أذونات الموقع في الجهاز',
                                ),
                              ),
                            ),
                            if (widget.controller.config.location
                                case final place?)
                              if (place.fromDevice)
                                Text(
                                  context.tr(
                                    'prayer.lastMeasurement',
                                    args: {
                                      'date': place.measuredAt == null
                                          ? context.prayerLabel('غير متاح')
                                          : LocalizationScope.maybeOf(
                                                  context,
                                                )?.formats.gregorianDateTime(
                                                  place.measuredAt!.toLocal(),
                                                ) ??
                                                place.measuredAt!
                                                    .toLocal()
                                                    .toString()
                                                    .split('.')
                                                    .first,
                                      'accuracy':
                                          LocalizationScope.maybeOf(
                                            context,
                                          )?.formats.number(
                                            place.accuracy?.round() ?? 0,
                                          ) ??
                                          '${place.accuracy?.round() ?? 0}',
                                    },
                                  ),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppPalette.of(context).muted,
                                  ),
                                ),
                            const SizedBox(height: 8),
                            if (_draft.location case final place?)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  Icons.place_outlined,
                                  color: AppPalette.of(context).tealHeading,
                                ),
                                title: Text(place.label),
                                subtitle: Text(
                                  place.zone,
                                  textDirection: TextDirection.ltr,
                                ),
                              ),
                            Text(
                              context.prayerLabel('الاختيار اليدوي'),
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => _pickLocation(map: false),
                              icon: const Icon(Icons.search),
                              label: Text(
                                context.prayerLabel('بحث عن دولة أو مدينة'),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _pickLocation(map: true),
                              icon: const Icon(Icons.map_outlined),
                              label: Text(
                                context.prayerLabel('تحديد نقطة على الخريطة'),
                              ),
                            ),
                            Text(
                              context.prayerLabel(
                                'بعد اختيار الموقع اضغط «حفظ إعدادات الصلاة».',
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppPalette.of(context).muted,
                              ),
                            ),
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: Text(
                                context.prayerLabel(
                                  'ضبط الإحداثيات والمنطقة الزمنية يدويًا',
                                ),
                                style: TextStyle(fontSize: 12),
                              ),
                              children: [
                                TextFormField(
                                  controller: _label,
                                  decoration: InputDecoration(
                                    labelText: context.prayerLabel(
                                      'اسم الموقع اليدوي',
                                    ),
                                  ),
                                  maxLength: 100,
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? context.prayerLabel('اكتب اسماً للموقع')
                                      : null,
                                ),
                                for (final entry in [
                                  (
                                    _lat,
                                    context.prayerLabel(
                                      'خط العرض (-90 إلى 90)',
                                    ),
                                    90,
                                  ),
                                  (
                                    _lng,
                                    context.prayerLabel(
                                      'خط الطول (-180 إلى 180)',
                                    ),
                                    180,
                                  ),
                                ])
                                  TextFormField(
                                    controller: entry.$1,
                                    textDirection: TextDirection.ltr,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        ),
                                    decoration: InputDecoration(
                                      labelText: context.prayerLabel(entry.$2),
                                    ),
                                    validator: (value) {
                                      final n = _angle(value ?? '');
                                      return n == null ||
                                              !n.isFinite ||
                                              n.abs() > entry.$3
                                          ? context.prayerLabel(
                                              'أدخل إحداثية صحيحة',
                                            )
                                          : null;
                                    },
                                  ),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    context.prayerLabel(
                                      'المنطقة الزمنية للموقع',
                                    ),
                                  ),
                                  subtitle: Text(
                                    _zone,
                                    textDirection: TextDirection.ltr,
                                  ),
                                  trailing: const Icon(Icons.chevron_left),
                                  onTap: _pickZone,
                                ),
                                TextButton(
                                  onPressed: () async {
                                    final owner = _scope;
                                    final state = await widget.controller
                                        .deviceStatus();
                                    final zone = state['zone'];
                                    if (mounted &&
                                        owner == _scope &&
                                        zone is String &&
                                        tz.timeZoneDatabase.locations
                                            .containsKey(zone)) {
                                      setState(() => _zone = zone);
                                    }
                                  },
                                  child: Text(
                                    context.prayerLabel(
                                      'استخدام المنطقة الزمنية الحالية للجهاز',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      _panel(
                        context,
                        Column(
                          children: [
                            DropdownButtonFormField<PrayerMethod>(
                              initialValue: _draft.method,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: context.prayerLabel('طريقة الحساب'),
                              ),
                              items: [
                                for (final method in PrayerMethod.values)
                                  DropdownMenuItem(
                                    value: method,
                                    child: Text(method.displayLabel(context)),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(
                                    () =>
                                        _draft = _draft.copyWith(method: value),
                                  );
                                }
                              },
                            ),
                            if (_draft.method == PrayerMethod.custom) ...[
                              _calculationField(_fajrAngle, 'prayer.fajrAngle'),
                              _calculationField(_ishaAngle, 'prayer.ishaAngle'),
                              _calculationField(
                                _ishaInterval,
                                'prayer.ishaInterval',
                                interval: true,
                              ),
                              const SizedBox(height: 8),
                              Text(context.tr('prayer.ishaIntervalHelp')),
                            ],
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                context.prayerLabel('حساب العصر الحنفي'),
                              ),
                              subtitle: Text(
                                context.prayerLabel(
                                  'عند الإيقاف يستخدم حساب العصر الشافعي',
                                ),
                              ),
                              value: _draft.hanafi,
                              onChanged: (v) => setState(
                                () => _draft = _draft.copyWith(hanafi: v),
                              ),
                            ),
                            DropdownButtonFormField<String>(
                              initialValue: _draft.highLatitude,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: context.prayerLabel(
                                  'خطوط العرض العالية',
                                ),
                              ),
                              items: [
                                for (final e in {
                                  'recommended': context.prayerLabel(
                                    'القاعدة الموصى بها للموقع',
                                  ),
                                  'middle': context.prayerLabel('منتصف الليل'),
                                  'seventh': context.prayerLabel('سُبع الليل'),
                                  'angle': context.prayerLabel(
                                    'حسب زاوية الشفق',
                                  ),
                                }.entries)
                                  DropdownMenuItem(
                                    value: e.key,
                                    child: Text(e.value),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(
                                    () => _draft = _draft.copyWith(
                                      highLatitude: v,
                                    ),
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            Text(
                              context.prayerLabel(
                                'الطرق حسابية وقد تختلف عن التوقيت الرسمي. أم القرى: يمكن زيادة تصحيح العشاء 30 دقيقة في رمضان حسب اعتمادك المحلي.',
                              ),
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      _panel(
                        context,
                        Column(
                          children: [
                            Text(
                              context.prayerLabel('تصحيح المواقيت بالدقائق'),
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            for (final prayer in PrayerName.values)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(prayer.displayLabel(context)),
                                  ),
                                  IconButton(
                                    tooltip: context.tr(
                                      'prayer.subtractMinute',
                                      args: {
                                        'prayer': prayer.displayLabel(context),
                                      },
                                    ),
                                    onPressed: () => _setOffset(
                                      prayer,
                                      (_draft.adjustments[prayer.name] ?? 0) -
                                          1,
                                    ),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _editOffset(prayer),
                                    child: Text(
                                      '${_draft.adjustments[prayer.name] ?? 0}',
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: context.tr(
                                      'prayer.addMinute',
                                      args: {
                                        'prayer': prayer.displayLabel(context),
                                      },
                                    ),
                                    onPressed: () => _setOffset(
                                      prayer,
                                      (_draft.adjustments[prayer.name] ?? 0) +
                                          1,
                                    ),
                                    icon: const Icon(Icons.add_circle_outline),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _saving || widget.controller.locating
                            ? null
                            : _save,
                        icon: const Icon(Icons.check),
                        label: Text(
                          _saving
                              ? context.prayerLabel('جارٍ الحفظ…')
                              : context.prayerLabel('حفظ إعدادات الصلاة'),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final owner = _scope;
                          final yes = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(
                                context.prayerLabel(
                                  'مسح الموقع وإعدادات الصلاة؟',
                                ),
                              ),
                              content: Text(
                                context.prayerLabel(
                                  'تلغي تذكيرات الصلاة لهذا الحساب وتبقى بقية بياناتك محفوظة.',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: Text(context.prayerLabel('إلغاء')),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: Text(context.prayerLabel('مسح')),
                                ),
                              ],
                            ),
                          );
                          if (mounted && yes == true && owner == _scope) {
                            await widget.controller.reset();
                            if (mounted) setState(_fill);
                          }
                        },
                        child: Text(
                          context.prayerLabel('مسح الموقع وإعدادات هذا القسم'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
