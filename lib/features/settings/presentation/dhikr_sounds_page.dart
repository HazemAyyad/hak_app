import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../../startup/offline_downloads_page.dart';
import '../../../app_appearance.dart';
import '../../../core/localization/app_localization.dart';
import '../../../navigation/settings_header.dart';
import '../../prayer/data/adhan_library.dart';
import '../../admin/data/managed_audio.dart';
import '../data/app_settings.dart';
import '../data/dhikr_sound_library.dart';
import '../data/dhikr_recitation_catalog.dart';
import '../data/reminder_controller.dart';

class DhikrSoundsPage extends StatefulWidget {
  const DhikrSoundsPage({
    super.key,
    required this.controller,
    required this.kind,
    this.audio,
    this.reading = false,
  });
  final ReminderController controller;
  final String kind;
  final AdhanPreviewAudio? audio;
  final bool reading;
  @override
  State<DhikrSoundsPage> createState() => _DhikrSoundsPageState();
}

class _DhikrSoundsPageState extends State<DhikrSoundsPage> {
  late final AppSettings owner = widget.controller.settings;
  late final library = DhikrSoundLibrary(
    widget.controller.channel,
    owner.scope,
    reading: widget.reading,
    kind: widget.kind,
  );
  late final audio = widget.audio ?? NativeAdhanPreview();
  List<DhikrRecording> recordings = [];
  List<Map<String, dynamic>> catalog = [];
  bool busy = true;
  String? playing, error;
  int generation = 0;
  bool get current => mounted && widget.controller.settings == owner;
  String get setting => widget.reading ? 'recitation' : 'sound';
  String get selected => owner.text('${widget.kind}.$setting', 'default');
  String label(String key) =>
      context.tr('settings.dhikr${widget.reading ? 'Reading' : 'Sound'}.$key');
  String name(String id) => switch (id) {
    'default' => label('default'),
    'light' || 'knock' => context.tr('settings.dhikrSound.$id'),
    _ =>
      recordings.where((r) => r.id == id).firstOrNull?.name ?? label('missing'),
  };

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(changed);
    unawaited(refresh());
  }

  void changed() {
    if (!current) {
      ++generation;
      unawaited(audio.stop());
      if (mounted) setState(() {});
    } else {
      setState(() {});
    }
  }

  Future<void> refresh({bool releaseBusy = true}) async {
    try {
      final values = await library.load();
      final sources = widget.reading
          ? await DhikrRecitationCatalog.load()
          : <Map<String, dynamic>>[];
      if (current) {
        setState(() {
          recordings = values;
          catalog = sources;
          error = null;
        });
      }
    } catch (_) {
      if (current) {
        setState(() => error = context.tr('settings.dhikrSound.failed'));
      }
    } finally {
      if (current && releaseBusy) setState(() => busy = false);
    }
  }

  Future<void> stop() async {
    ++generation;
    if (mounted) setState(() => playing = null);
    await audio.stop();
  }

  Future<void> preview(String id) async {
    if (!current) return;
    if (playing == id) {
      await stop();
      return;
    }
    await stop();
    if (!current) return;
    final attempt = ++generation;
    setState(() {
      playing = id;
      error = null;
    });
    try {
      final tracks = await library.previewTracks(widget.kind, id);
      if (!current || generation != attempt) return;
      final quranAudio = widget.controller.activity.quran.audio;
      if (quranAudio.playing) await quranAudio.toggle();
      if (!current || generation != attempt) return;
      for (final uri in tracks) {
        if (!current || generation != attempt) return;
        await audio.play(uri);
      }
    } catch (_) {
      if (current && generation == attempt) {
        setState(() => error = context.tr('settings.dhikrSound.failed'));
      }
    } finally {
      if (current && generation == attempt) setState(() => playing = null);
    }
  }

  Future<void> choose(String id, {bool duringImport = false}) async {
    if (!current || (busy && !duringImport)) return;
    await stop();
    if (!current) return;
    setState(() => busy = true);
    try {
      await owner.set('${widget.kind}.$setting', id);
      if (owner.error != null) throw StateError('save');
      await widget.controller.reconcile();
      if (current) setState(() => error = null);
    } catch (_) {
      if (current) {
        setState(() => error = context.tr('settings.dhikrSound.failed'));
      }
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    if (!current || busy) return;
    await stop();
    if (!current) return;
    setState(() => busy = true);
    String? last;
    String? failure;
    try {
      final files = await openFiles(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'MP3',
            extensions: ['mp3'],
            mimeTypes: ['audio/mpeg'],
          ),
        ],
      );
      for (final file in files) {
        if (!current) return;
        last = (await library.add(file)).id;
      }
    } catch (_) {
      failure =
          'settings.dhikr${widget.reading ? 'Reading' : 'Sound'}.importFailed';
    } finally {
      if (current) {
        await refresh(releaseBusy: false);
        if (last != null && current) await choose(last, duringImport: true);
        if (last != null && current) {
          unawaited(
            widget.controller.activity.quran.account.syncSettings?.call(),
          );
        }
        if (current) setState(() => busy = false);
        if (current && failure != null) {
          setState(() => error = context.tr(failure!));
        }
      }
    }
  }

  Future<void> remove(String id) async {
    if (!current || busy) return;
    await stop();
    if (!current) return;
    setState(() => busy = true);
    try {
      for (final kind in ['morning', 'evening', 'sleep']) {
        if (!current) return;
        if (owner.text('$kind.$setting', 'default') == id) {
          await owner.set('$kind.$setting', 'default');
        }
      }
      if (owner.error != null) throw StateError('save');
      await widget.controller.reconcile();
      if (!current) return;
      await library.remove(id);
      unawaited(widget.controller.activity.quran.account.syncSettings?.call());
      await refresh(releaseBusy: false);
    } catch (_) {
      if (current) {
        setState(() => error = context.tr('settings.dhikrSound.failed'));
      }
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> download(Map<String, dynamic> row) async {
    if (!current || busy) return;
    await stop();
    if (!current) return;
    setState(() => busy = true);
    try {
      final added = await library.download(row);
      if (!current) return;
      await refresh(releaseBusy: false);
      if (current) await choose(added.id, duringImport: true);
    } catch (_) {
      if (current) {
        setState(() => error = label('importFailed'));
      }
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> previewManaged(Map<String, dynamic> row) async {
    if (!current || busy) return;
    final id = 'managed:${row['id']}';
    if (playing == id) {
      await stop();
      return;
    }
    await stop();
    final attempt = ++generation;
    if (!current) return;
    setState(() => playing = id);
    try {
      final media = widget.controller.activity.quran.audio;
      if (media.playing) await media.toggle();
      if (!current || attempt != generation) return;
      await audio.play(Uri.parse(row['url'] as String));
    } catch (_) {
      if (current && attempt == generation) {
        setState(() => error = context.tr('settings.dhikrSound.failed'));
      }
    } finally {
      if (current && attempt == generation) setState(() => playing = null);
    }
  }

  @override
  void dispose() {
    ++generation;
    widget.controller.removeListener(changed);
    unawaited(audio.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppPalette.of(context).background,
      body: current
          ? ListView(
              padding: EdgeInsets.zero,
              children: [
                SettingsHeader(
                  title: label('title'),
                  subtitle: context.tr('reminder.${widget.kind}'),
                  icon: Icons.library_music_outlined,
                ),
                if (widget.reading)
                  ListTile(
                    leading: const Icon(Icons.download_outlined),
                    title: Text(
                      offlineLabel(
                        context,
                        'تنزيل تسجيلات الأذكار',
                        'Download dhikr recordings',
                        'Zikir kayıtlarını indir',
                      ),
                    ),
                    onTap: () => openOfflineDownloads(context),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.tr(
                          'settings.dhikrSound.current',
                          args: {'name': name(selected)},
                        ),
                        key: const ValueKey('dhikr-current-sound'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextButton.icon(
                        onPressed: busy ? null : () => preview(selected),
                        icon: Icon(
                          playing == selected ? Icons.stop : Icons.play_arrow,
                        ),
                        label: Text(
                          context.tr(
                            playing == selected
                                ? 'settings.dhikrSound.stop'
                                : 'settings.dhikrSound.preview',
                          ),
                        ),
                      ),
                      Text(label('info')),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: busy ? null : add,
                        icon: const Icon(Icons.audio_file_outlined),
                        label: Text(label('add')),
                      ),
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      for (final id in [
                        'default',
                        if (!widget.reading) ...['light', 'knock'],
                        ...recordings.map((r) => r.id),
                      ])
                        Card(
                          child: ListTile(
                            key: ValueKey('dhikr-sound-$id'),
                            selected: selected == id,
                            leading: Icon(
                              selected == id
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                            ),
                            title: Text(name(id)),
                            subtitle: Text(
                              context.tr(
                                selected == id
                                    ? 'settings.dhikrSound.selected'
                                    : 'settings.dhikrSound.select',
                              ),
                            ),
                            onTap: busy ? null : () => choose(id),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: context.tr(
                                    'settings.dhikrSound.preview',
                                  ),
                                  onPressed: busy ? null : () => preview(id),
                                  icon: Icon(
                                    playing == id
                                        ? Icons.stop
                                        : Icons.play_arrow,
                                  ),
                                ),
                                if (!['default', 'light', 'knock'].contains(id))
                                  IconButton(
                                    tooltip: context.tr(
                                      'settings.dhikrSound.delete',
                                    ),
                                    onPressed: busy ? null : () => remove(id),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      for (final row
                          in [
                            ...catalog,
                            ...ManagedAudioRegistry.entries,
                          ].where(
                            (r) => widget.reading
                                ? DhikrRecitationCatalog.supports(
                                    r,
                                    widget.kind,
                                  )
                                : r['type'] == 'dhikr' &&
                                      r['published'] == true,
                          ))
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  row['title'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(row['source'] as String),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton.icon(
                                      onPressed: busy
                                          ? null
                                          : () => previewManaged(row),
                                      icon: Icon(
                                        playing == 'managed:${row['id']}'
                                            ? Icons.stop
                                            : Icons.play_arrow,
                                      ),
                                      label: Text(
                                        context.tr(
                                          'settings.dhikrSound.preview',
                                        ),
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: busy
                                          ? null
                                          : () => download(row),
                                      icon: const Icon(Icons.download),
                                      label: Text(
                                        context.tr(
                                          'settings.dhikrSound.download',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            )
          : Center(
              child: Text(context.tr('settings.dhikrSound.accountChanged')),
            ),
    ),
  );
}
