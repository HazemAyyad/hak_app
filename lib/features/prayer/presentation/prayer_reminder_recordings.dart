part of 'prayer_page.dart';

/// Offline reminder choices, with optional recordings supplied by the user.
class PrayerReminderRecordingsPage extends StatefulWidget {
  const PrayerReminderRecordingsPage({
    super.key,
    required this.controller,
    this.beforeAudio,
  });
  final Future<void> Function()? beforeAudio;
  final PrayerController controller;
  @override
  State<PrayerReminderRecordingsPage> createState() =>
      _PrayerReminderRecordingsPageState();
}

class _PrayerReminderRecordingsPageState
    extends State<PrayerReminderRecordingsPage> {
  Set<String> available = {};
  final AdhanPreviewAudio audio = NativeAdhanPreview();
  PrayerName? playing;
  late String owner;
  late String variant;
  int generation = 0;
  PrayerName? busy;
  String? error;
  @override
  void initState() {
    super.initState();
    owner = widget.controller.scope;
    variant = widget.controller.reminderVariant;
    widget.controller.addListener(_changed);
    unawaited(_refresh());
  }

  void _changed() {
    if (owner != widget.controller.scope ||
        variant != widget.controller.reminderVariant) {
      owner = widget.controller.scope;
      variant = widget.controller.reminderVariant;
      generation++;
      playing = null;
      unawaited(audio.stop());
    }
    if (mounted) setState(() {});
  }

  bool saving = false;
  Future<void> _savePreferences(PrayerConfig next) async {
    if (saving || busy != null) return;
    setState(() => saving = true);
    try {
      await widget.controller.save(next);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String _label(PrayerName p) =>
      LocalizationScope.maybeOf(context)?.code == 'tr' ||
          (variant.startsWith('pn-') &&
              LocalizationScope.maybeOf(context)?.code == 'en')
      ? context.tr(
          'prayer.approaching',
          args: {'prayer': p.displayLabel(context)},
        )
      : variant == 'en'
      ? 'It is almost time for ${p.name[0].toUpperCase()}${p.name.substring(1)} prayer'
      : 'قرب وقت صلاة ${p.label}';

  Future<void> _preview(PrayerName prayer) async {
    final capturedOwner = owner,
        capturedVariant = variant,
        attempt = ++generation;
    final previewVariant = widget.controller.reminderVariantFor(
      prayer,
      widget.controller.now,
    );
    if (playing == prayer) {
      await audio.stop();
      if (mounted && attempt == generation) setState(() => playing = null);
      return;
    }
    setState(() {
      playing = prayer;
      error = null;
    });
    try {
      await audio.stop();
      await widget.beforeAudio?.call();
      final asset = prayerReminderAsset(previewVariant, prayer);
      final bytes = await rootBundle.load(asset);
      final root = await getApplicationSupportDirectory();
      final file = File(
        '${root.path}/haq-reminder-preview-$previewVariant-${prayer.name}.${asset.split('.').last}',
      );
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
      if (!mounted ||
          attempt != generation ||
          capturedOwner != widget.controller.scope ||
          capturedVariant != widget.controller.reminderVariant) {
        return;
      }
      await audio.play(file.uri);
    } catch (_) {
      if (mounted && attempt == generation) {
        setState(
          () => error = context.prayerLabel(
            'تعذّر تشغيل المعاينة على هذا الجهاز',
          ),
        );
      }
    } finally {
      if (mounted && attempt == generation) setState(() => playing = null);
    }
  }

  Future<void> _restore(PrayerName prayer) async {
    final captured = widget.controller.scope;
    final id = prayerReminderVoiceId(captured, prayer, variant: variant);
    try {
      final ok = await AdhanLibrary.bridge.invokeMethod<bool>(
        'removePrayerReminder',
        {'id': id},
      );
      if (!mounted || captured != widget.controller.scope || ok != true) return;
      await AccountRecordings.removed(captured, id);
      widget.controller.onCustomAdhanImported?.call();
      await _refresh();
      await widget.controller.save(widget.controller.config);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = context.prayerLabel(
            'تعذّرت استعادة الصوت المضمّن؛ أعد المحاولة',
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    generation++;
    unawaited(audio.dispose());
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final status = await AdhanLibrary.bridge.invokeMapMethod<String, dynamic>(
        'adhanStatus',
      );
      if (mounted) {
        setState(
          () => available = Set<String>.from(
            status?['reminderRecordings'] as List? ?? [],
          ),
        );
      }
    } catch (_) {}
  }

  Future<XFile> _downloadManagedRecording(
    Map<String, dynamic> recording,
  ) async {
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    try {
      final response = await client.get<ResponseBody>(
        recording['url'] as String,
        options: Options(responseType: ResponseType.stream),
      );
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.data!.stream) {
        if (bytes.length + chunk.length > 4 * 1024 * 1024) {
          throw const FormatException('Recording too large');
        }
        bytes.add(chunk);
      }
      return XFile.fromData(
        bytes.takeBytes(),
        name: 'haq-reminder.mp3',
        mimeType: 'audio/mpeg',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _chooseManagedRecording(PrayerName prayer) async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('تسجيلات حق المنشورة'),
              subtitle: Text(
                'يُحمّل التسجيل بعد اختياره ويصبح متاحًا دون اتصال.',
              ),
            ),
            for (final row in ManagedAudioRegistry.entries.where(
              (row) => row['type'] == 'reminder' && row['published'] == true,
            ))
              ListTile(
                title: Text(row['title'] as String),
                subtitle: Text(row['source'] as String),
                onTap: () => Navigator.pop(ctx, row),
              ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) await _import(prayer, recording: selected);
  }

  Future<void> _import(
    PrayerName prayer, {
    Map<String, dynamic>? recording,
  }) async {
    if (busy != null) return;
    final owner = widget.controller.scope;
    final importedVariant = widget.controller.reminderVariant;
    setState(() {
      busy = prayer;
      error = null;
    });
    File? temporary;
    try {
      final file = recording != null
          ? await _downloadManagedRecording(recording)
          : await openFile(
              acceptedTypeGroups: [
                const XTypeGroup(
                  label: 'تسجيل بشري MP3',
                  extensions: ['mp3'],
                  mimeTypes: ['audio/mpeg'],
                ),
              ],
            );
      if (file == null ||
          !mounted ||
          owner != widget.controller.scope ||
          importedVariant != widget.controller.reminderVariant) {
        return;
      }
      final size = await file.length();
      if (size < 1000 || size > 4 * 1024 * 1024) throw const FormatException();
      final bytes = await file.readAsBytes();
      if (!(bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) &&
          !(bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0)) {
        throw const FormatException();
      }
      final root = await getApplicationSupportDirectory();
      final id = prayerReminderVoiceId(owner, prayer, variant: importedVariant);
      temporary = File('${root.path}/$id-import.mp3');
      await temporary.writeAsBytes(bytes, flush: true);
      if (!mounted ||
          owner != widget.controller.scope ||
          importedVariant != widget.controller.reminderVariant) {
        return;
      }
      final ok = await AdhanLibrary.bridge.invokeMethod<bool>(
        'preparePrayerReminder',
        {'id': id, 'path': temporary.path},
      );
      if (ok != true) throw const FormatException();
      if (recording == null) {
        await AccountRecordings.added(
          owner,
          id,
          temporary,
          name: prayer.name,
          purpose: 'prayer',
        );
        widget.controller.onCustomAdhanImported?.call();
      }
      await _refresh();
      if (mounted && owner == widget.controller.scope) {
        await widget.controller.save(widget.controller.config);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = context.prayerLabel(
            'تعذّر إضافة التسجيل. استخدم MP3 صالحًا لا يتجاوز 30 ثانية و4 ميغابايت.',
          ),
        );
      }
    } finally {
      if (temporary != null && await temporary.exists()) {
        await temporary.delete();
      }
      if (mounted) setState(() => busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppPalette.of(context).background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SettingsHeader(
            title: context.prayerLabel('أصوات التذكير قبل الصلاة'),
            subtitle: context.prayerLabel(
              'صوت مضمّن لكل صلاة، أو تسجيلك الخاص',
            ),
            icon: Icons.mic_none,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
            child: Column(
              children: [
                _notice(
                  context,
                  context.tr('prayer.reminderSound.offlineNotice'),
                ),
                if (error != null) _notice(context, error!),
                if (Platform.isIOS &&
                    widget.controller.config.reminderSound ==
                        PrayerReminderSound.wake)
                  _notice(context, context.tr('prayer.reminderSound.iosShort')),
                _panel(
                  context,
                  Column(
                    children: [
                      DropdownButtonFormField<PrayerReminderSound>(
                        key: ValueKey(
                          'reminder-sound-${widget.controller.config.reminderSound.name}',
                        ),
                        initialValue: widget.controller.config.reminderSound,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.tr('prayer.reminderSound.title'),
                        ),
                        items: [
                          for (final sound in PrayerReminderSound.values.where(
                            (sound) =>
                                sound != PrayerReminderSound.defaultVoice,
                          ))
                            DropdownMenuItem(
                              value: sound,
                              child: Text(
                                context.tr(
                                  'prayer.reminderSound.${sound.name}',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: saving || busy != null
                            ? null
                            : (sound) {
                                if (sound != null) {
                                  _savePreferences(
                                    widget.controller.config.copyWith(
                                      reminderSound: sound,
                                    ),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ),
                for (final prayer in PrayerName.values.where(
                  (p) => p != PrayerName.sunrise,
                ))
                  _panel(
                    context,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _label(prayer),
                          textDirection: contentTextDirection(_label(prayer)),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppPalette.of(context).heading,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          available.contains(
                                prayerReminderVoiceId(
                                  widget.controller.scope,
                                  prayer,
                                  variant: variant,
                                ),
                              )
                              ? (variant == 'en'
                                    ? 'Your custom recording is ready'
                                    : context.prayerLabel(
                                        'تسجيلك الخاص جاهز على هذا الجهاز',
                                      ))
                              : context.tr('prayer.reminderSound.available'),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            TextButton.icon(
                              onPressed: saving || busy != null
                                  ? null
                                  : () => _preview(prayer),
                              icon: Icon(
                                playing == prayer
                                    ? Icons.stop_circle_outlined
                                    : Icons.play_circle_outline,
                              ),
                              label: Text(
                                playing == prayer
                                    ? context.prayerLabel('إيقاف / Stop')
                                    : context.prayerLabel('معاينة / Preview'),
                              ),
                            ),
                            if (available.contains(
                              prayerReminderVoiceId(
                                widget.controller.scope,
                                prayer,
                                variant: variant,
                              ),
                            ))
                              IconButton(
                                tooltip: context.tr(
                                  'prayer.restoreVoice',
                                  args: {
                                    'prayer': prayer.displayLabel(context),
                                  },
                                ),
                                icon: const Icon(Icons.restore),
                                onPressed: () => _restore(prayer),
                              ),
                            busy == prayer
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(),
                                  )
                                : TextButton.icon(
                                    label: Text(
                                      context.tr(
                                        'requested.addRecording',
                                        fallback: 'إضافة صوت من جهازك',
                                      ),
                                    ),
                                    icon: const Icon(Icons.audio_file_outlined),
                                    onPressed: busy != null || saving
                                        ? null
                                        : () => _import(prayer),
                                  ),
                            if (ManagedAudioRegistry.entries.any(
                              (row) =>
                                  row['type'] == 'reminder' &&
                                  row['published'] == true,
                            ))
                              TextButton.icon(
                                onPressed: busy != null || saving
                                    ? null
                                    : () => _chooseManagedRecording(prayer),
                                icon: const Icon(Icons.library_music_outlined),
                                label: const Text('مكتبة حق'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
