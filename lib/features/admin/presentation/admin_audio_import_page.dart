import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../account/data/app_session.dart';
import '../../prayer/data/prayer_alert.dart';
import '../../quran/data/haq_api.dart';
import '../../quran/data/quran_audio_models.dart';
import '../../settings/data/dhikr_recitation_catalog.dart';
import 'admin_media_preview.dart';

/// Imports files only. The editor still saves, reviews and publishes the catalog.
class AdminAudioImportPage extends StatefulWidget {
  const AdminAudioImportPage({
    super.key,
    required this.session,
    this.initialType,
  });
  final AppSession session;
  final String? initialType;
  @override
  State<AdminAudioImportPage> createState() => _AdminAudioImportPageState();
}

class _AdminAudioImportPageState extends State<AdminAudioImportPage> {
  late String type = widget.initialType ?? 'dhikr';
  bool busy = false, stopping = false;
  String? error, progress, token, url, fileUrl;
  Map<String, dynamic>? source;
  final completed = <int>{};
  final chosen = <int>{};
  final groups = <String>{};
  String title = '', publisher = '', reference = haqApiBase;
  final types = const {
    'dhikr': 'نداء تذكير الأذكار',
    'adhkar_recitation': 'قراءة الأذكار كاملة',
    'adhan': 'الأذان',
    'recitation': 'تلاوات القرآن',
    'reminder': 'تنبيه قبل الصلاة',
    'religious': 'تسجيل ديني',
  };
  void reset() {
    token = null;
    url = null;
    fileUrl = null;
    completed.clear();
    chosen.clear();
    groups.clear();
    source = null;
    error = null;
    progress = null;
    title = '';
    publisher = '';
    reference = haqApiBase;
  }

  Future<Map<String, dynamic>?> pick(List<Map<String, dynamic>> options) =>
      showDialog<Map<String, dynamic>>(
        context: context,
        builder: (context) {
          String query = '';
          return StatefulBuilder(
            builder: (context, update) => AlertDialog(
              title: const Text('اختر مصدر الصوت'),
              content: SizedBox(
                width: 500,
                height: 440,
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'بحث بالاسم',
                      ),
                      onChanged: (v) => update(() => query = v),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final row in options.where(
                            (r) => '${r['title']}'.toLowerCase().contains(
                              query.toLowerCase(),
                            ),
                          ))
                            ListTile(
                              title: Text('${row['title']}'),
                              onTap: () => Navigator.pop(context, row),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إلغاء'),
                ),
              ],
            ),
          );
        },
      );
  Future<void> selectSource() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final List<Map<String, dynamic>> options;
      if (type == 'recitation') {
        final catalog = await QuranAudioCatalog.load();
        options = [
          for (final r in catalog.recitations.where(
            (r) => !r.verseAudio && !r.id.startsWith('managed:'),
          ))
            {
              'title': '${r.name} — ${r.style}',
              'url': r.server,
              'surahs': r.chapters.toList()..sort(),
              'source': r.name,
              'source_url': Uri.parse(r.server).origin,
            },
        ];
      } else if (type == 'adhkar_recitation') {
        options = await DhikrRecitationCatalog.load();
      } else if (type == 'adhan') {
        options = [
          for (final v in allAdhanVoices.where(
            (v) => !v.custom && !v.id.startsWith('managed-'),
          ))
            {
              'title': v.name,
              'url': v.uri.toString(),
              if (v.asset != null) 'asset': v.asset,
              if (v.id.startsWith('nusuk-')) 'voice': v.id,
              'source': v.source,
              'source_url': v.sourceUrl,
            },
        ];
      } else if (type == 'reminder') {
        options = [
          for (final variant in [
            'ar-ps',
            'ar-eg',
            'ar-gulf',
            'en',
            'pn-current',
            'pn-old',
          ])
            for (final prayer in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'])
              {
                'title':
                    '${const {'fajr': 'قبل الفجر', 'dhuhr': 'قبل الظهر', 'asr': 'قبل العصر', 'maghrib': 'قبل المغرب', 'isha': 'قبل العشاء'}[prayer]} — ${const {'ar-ps': 'فلسطيني', 'ar-eg': 'مصري', 'ar-gulf': 'خليجي', 'en': 'English', 'pn-current': 'PRAYER NOW الحالي', 'pn-old': 'PRAYER NOW القديم'}[variant]}',
                'asset': 'assets/prayer/reminders/$variant/$prayer.mp3',
                'source': variant.startsWith('pn-')
                    ? 'PRAYER NOW'
                    : 'حق — نداء مولّد',
                'source_url': haqApiBase,
              },
        ];
      } else {
        options = [
          for (final kind in ['morning', 'evening', 'sleep'])
            {
              'title':
                  'نداء أذكار ${const {'morning': 'الصباح', 'evening': 'المساء', 'sleep': 'النوم'}[kind]}',
              'asset': 'assets/prayer/reminders/dhikr-$kind.mp3',
              'source': 'حق — نداء مولّد',
              'source_url': haqApiBase,
            },
        ];
      }
      if (!mounted) return;
      final next = await pick(options);
      if (next == null || !mounted) return;
      setState(() {
        reset();
        source = next;
        groups.addAll(List<String>.from(next['groups'] as List? ?? []));
        title = next['title'] as String;
        publisher = next['source'] as String;
        reference = next['source_url'] as String;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر تحميل قائمة المصادر');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> selectSurahs() async {
    final available = List<int>.from(source?['surahs'] as List? ?? []);
    final selected = {...chosen};
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('السور المطلوب تنزيلها'),
          content: SizedBox(
            width: 460,
            height: 430,
            child: Column(
              children: [
                CheckboxListTile(
                  title: const Text('تحديد الكل'),
                  value: selected.length == available.length,
                  onChanged: (v) => update(() {
                    selected.clear();
                    if (v == true) selected.addAll(available);
                  }),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final n in available)
                        CheckboxListTile(
                          title: Text('سورة $n'),
                          value: selected.contains(n),
                          onChanged: completed.contains(n)
                              ? null
                              : (v) => update(() {
                                  v == true
                                      ? selected.add(n)
                                      : selected.remove(n);
                                }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, selected..addAll(completed)),
              child: const Text('اختيار'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        chosen.clear();
        chosen.addAll(result);
      });
    }
  }

  Future<Map<String, dynamic>> request(Object data) =>
      widget.session.adminRequest(
        'POST',
        'workspace/audio/media',
        data: data,
        timeout: const Duration(minutes: 4),
      );
  void accept(Map<String, dynamic> data, int? surah) {
    token = data['batch_token'] as String;
    url = data['url'] as String;
    fileUrl = data['file_url'] as String;
    if (surah != null) completed.add(surah);
  }

  Future<void> upload() async {
    if (busy) return;
    if (type == 'adhkar_recitation' && groups.isEmpty) {
      setState(() => error = 'حدّد مجموعة الأذكار لهذا التسجيل.');
      return;
    }
    final selectedGroups = {...groups};
    setState(() {
      busy = true;
      stopping = false;
      error = null;
    });
    try {
      final files = type == 'recitation'
          ? await openFiles(
              acceptedTypeGroups: [
                const XTypeGroup(
                  label: 'MP3',
                  extensions: ['mp3'],
                  mimeTypes: ['audio/mpeg'],
                ),
              ],
            )
          : [
              ?await openFile(
                acceptedTypeGroups: [
                  const XTypeGroup(
                    label: 'MP3',
                    extensions: ['mp3'],
                    mimeTypes: ['audio/mpeg'],
                  ),
                ],
              ),
            ];
      if (files.isEmpty || !mounted) return;
      // Validate the complete selection before starting a new upload batch.
      final numbers = <int>{};
      for (final file in files) {
        if (await file.length() >
            (['recitation', 'adhkar_recitation'].contains(type) ? 100 : 20) *
                1024 *
                1024) {
          throw const FormatException('حجم الملف أكبر من المسموح');
        }
        if (type == 'recitation') {
          final match = RegExp(
            r'^([0-9]{1,3})\.mp3$',
            caseSensitive: false,
          ).firstMatch(file.name);
          final n = match == null ? 0 : int.parse(match[1]!);
          if (n < 1 || n > 114 || !numbers.add(n)) {
            throw const FormatException(
              'سمّ ملفات القرآن بأرقام السور مثل 001.mp3 و002.mp3 دون تكرار',
            );
          }
        }
      }
      setState(() {
        reset();
        groups.addAll(selectedGroups);
        title = type == 'recitation' ? 'تلاوات مرفوعة' : files.first.name;
        publisher = 'تسجيل مرفوع من الإدارة';
      });
      for (var i = 0; i < files.length && !stopping; i++) {
        if (!mounted || !widget.session.admin) return;
        final file = files[i];
        final n = type == 'recitation'
            ? int.parse(file.name.split('.').first)
            : null;
        setState(
          () => progress = 'رفع ${i + 1} من ${files.length}: ${file.name}',
        );
        final result = await request(
          FormData.fromMap({
            'type': type,
            'surah': ?n,
            'batch_token': ?token,
            'file': MultipartFile.fromStream(
              () => file.openRead(),
              await file.length(),
              filename: file.name,
            ),
          }),
        );
        if (!mounted) return;
        setState(() => accept(result, n));
        if (i + 1 < files.length) {
          await Future<void>.delayed(const Duration(milliseconds: 1100));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : 'تعذّر رفع الملف. الملفات المكتملة محفوظة ويمكن استخدامها.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  Future<void> download() async {
    if (source == null || busy || (type == 'recitation' && chosen.isEmpty)) {
      return;
    }
    setState(() {
      busy = true;
      stopping = false;
      error = null;
    });
    try {
      final tasks = type == 'recitation'
          ? (chosen.difference(completed).toList()..sort())
          : <int?>[null];
      for (var i = 0; i < tasks.length && !stopping; i++) {
        if (!mounted || !widget.session.admin) return;
        final n = tasks[i];
        setState(
          () => progress =
              'تنزيل ${i + 1} من ${tasks.length}${n == null ? '' : ' • سورة $n'}',
        );
        final Map<String, dynamic> data = {
          'type': type,
          if (type == 'adhkar_recitation') 'source_id': source!['id'],
          'batch_token': ?token,
          'surah': ?n,
        };
        if (source!['asset'] case final String asset) {
          final bytes = await rootBundle.load(asset);
          data['file'] = MultipartFile.fromBytes(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
            filename: 'recording.mp3',
          );
        } else if (source!['voice'] != null) {
          data['voice'] = source!['voice'];
        } else {
          data['url'] = n == null
              ? source!['url']
              : '${source!['url']}${n.toString().padLeft(3, '0')}.mp3';
        }
        final result = await request(
          data.containsKey('file') ? FormData.fromMap(data) : data,
        );
        if (!mounted) return;
        setState(() => accept(result, n));
        if (i + 1 < tasks.length) {
          await Future<void>.delayed(const Duration(milliseconds: 1100));
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'تعذّر تنزيل بعض الملفات. يمكنك إعادة المحاولة لإكمال السور المتبقية أو استخدام الملفات المكتملة.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('إضافة ملفات إلى المكتبة الصوتية')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'ارفع ملفاتك أو اختر من المصادر الموجودة لتنزيل نسخة إلى الخادم. بعد الاستيراد، احفظ التسجيل ثم راجعه وانشره من المكتبة الصوتية.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: type,
            decoration: const InputDecoration(labelText: 'نوع التسجيل'),
            items: [
              for (final e in types.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: busy
                ? null
                : (v) => setState(() {
                    type = v!;
                    reset();
                  }),
          ),
          const SizedBox(height: 16),
          Text(
            type == 'recitation'
                ? 'MP3 حتى 100 ميغابايت للملف. سمّ الملفات بأرقام السور: 001.mp3 إلى 114.mp3. يمكنك اختيار عدة ملفات.'
                : type == 'adhkar_recitation'
                ? 'قراءة مجموعة الأذكار كاملة بصيغة MP3، حتى 100 ميغابايت وساعتين. حدّد مجموعاتها أدناه.'
                : 'MP3 حتى 20 ميغابايت للملف.',
          ),
          if (type == 'adhkar_recitation')
            Wrap(
              spacing: 8,
              children: [
                for (final entry in const {
                  'morning': 'الصباح',
                  'evening': 'المساء',
                  'sleep': 'النوم',
                }.entries)
                  FilterChip(
                    label: Text(entry.value),
                    selected: groups.contains(entry.key),
                    onSelected: busy
                        ? null
                        : (selected) => setState(() {
                            selected
                                ? groups.add(entry.key)
                                : groups.remove(entry.key);
                          }),
                  ),
              ],
            ),
          OutlinedButton.icon(
            onPressed: busy ? null : upload,
            icon: const Icon(Icons.upload_file),
            label: const Text('رفع من الجهاز'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : selectSource,
            icon: const Icon(Icons.library_music),
            label: const Text('اختيار من المصادر الموجودة'),
          ),
          if (source != null) ...[
            Text('المصدر المختار: $title'),
            if (source!['asset'] case final String asset)
              AdminMediaPreview(key: ValueKey(asset), path: asset, asset: true)
            else if (source!['url'] case final String remote)
              AdminMediaPreview(
                key: ValueKey('$remote.${chosen.join(',')}'),
                path: type == 'recitation'
                    ? '$remote${(chosen.isEmpty ? (source!['surahs'] as List).first as int : (chosen.toList()..sort()).first).toString().padLeft(3, '0')}.mp3'
                    : remote,
              ),
            if (type == 'recitation')
              TextButton(
                onPressed: busy ? null : selectSurahs,
                child: Text('اختيار السور (${chosen.length})'),
              ),
            FilledButton.icon(
              onPressed:
                  busy ||
                      (type == 'recitation' && chosen.isEmpty) ||
                      (type != 'recitation' && url != null)
                  ? null
                  : download,
              icon: const Icon(Icons.download),
              label: const Text('تنزيل الملفات إلى الخادم'),
            ),
          ],
          if (busy) ...[
            const LinearProgressIndicator(),
            Text(progress ?? 'جارٍ تجهيز الملفات'),
            TextButton(
              onPressed: () => setState(() => stopping = true),
              child: const Text('إيقاف بعد الملف الحالي'),
            ),
          ],
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (fileUrl != null)
            AdminMediaPreview(key: ValueKey(fileUrl), path: fileUrl!),
          if (url != null) ...[
            Text(
              type == 'recitation'
                  ? 'اكتمل ${completed.length} سورة'
                  : 'التسجيل جاهز',
            ),
            FilledButton(
              onPressed: busy || (type == 'adhkar_recitation' && groups.isEmpty)
                  ? null
                  : () => Navigator.pop(context, <String, dynamic>{
                      'title': title,
                      'type': type,
                      'url': url,
                      'source': publisher,
                      'source_url': reference,
                      'surahs': completed.toList()..sort(),
                      'groups': groups.toList(),
                    }),
              child: const Text('استخدام الملفات في مسودة التسجيل'),
            ),
          ],
        ],
      ),
    ),
  );
}
