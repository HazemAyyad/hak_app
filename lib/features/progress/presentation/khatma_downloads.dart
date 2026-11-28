part of 'progress_page.dart';

class _KhatmaDownloads extends StatefulWidget {
  const _KhatmaDownloads({required this.c});
  final ProgressController c;
  @override
  State<_KhatmaDownloads> createState() => _KhatmaDownloadsState();
}

class _KhatmaDownloadsState extends State<_KhatmaDownloads> {
  QuranMedia get _media => widget.c.activity.quran.audio;
  late Future<void> _ready = _media.initialize();
  final Set<int> _selected = {};
  bool _busy = false;
  String? _error;

  final Map<(String, String, int), List<QuranAudioTrack>> _trackCache = {};
  List<QuranAudioTrack> _tracks(QuranRecitation reciter, int surah) =>
      _trackCache.putIfAbsent(
        (reciter.id, reciter.updated, surah),
        () => [
          if (reciter.chapters.contains(surah))
            for (final verse in widget.c.repository.surahVerses(surah))
              reciter.track(widget.c.repository, surah, ayah: verse.ayah),
        ],
      );

  Future<void> _enqueue(QuranRecitation reciter, Iterable<int> surahs) async {
    if (_busy || !widget.c.available) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _media.downloads.enqueueAll([
        for (final surah in surahs) ..._tracks(reciter, surah),
      ]);
    } catch (_) {
      if (mounted) {
        _error = _kt(
          context,
          'تعذّر بدء التحميل، حاول مجددًا',
          'Unable to start download. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseReciter() async {
    final catalog = _media.catalog;
    if (catalog == null) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: false,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: .72,
        child: Column(
          children: [
            Text(
              _kt(context, 'اختيار القارئ', 'Choose reciter'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: [
                  for (final reciter in catalog.approvedRecitations.where(
                    (r) => r.verseAudio,
                  ))
                    ListTile(
                      trailing: _media.selection(verse: true).id == reciter.id
                          ? Icon(Icons.check_circle, color: _kAccent(context))
                          : const Icon(Icons.circle_outlined),
                      title: Text(reciter.localizedName(context)),
                      onTap: () async {
                        await _media.select(reciter);
                        if (sheet.mounted) Navigator.pop(sheet);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(_selected.clear);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context), accent = _kAccent(context);
    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: Text(_kt(context, 'إدارة التحميلات', 'Manage downloads')),
        backgroundColor: p.surface,
      ),
      body: FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || _media.catalog == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _kt(
                      context,
                      'تعذّر تحميل قائمة القرّاء',
                      'Unable to load reciters',
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        setState(() => _ready = _media.initialize()),
                    child: Text(_kt(context, 'إعادة المحاولة', 'Retry')),
                  ),
                ],
              ),
            );
          }
          return ListenableBuilder(
            listenable: _media,
            builder: (context, _) {
              if (!widget.c.available) return const SizedBox.shrink();
              final reciter = _media.selection(verse: true);
              final surahs = widget.c.repository.surahs;
              final available = surahs
                  .where((s) => reciter.chapters.contains(s.id))
                  .toList();
              final finished = available
                  .where(
                    (s) => _tracks(reciter, s.id).every(
                      (t) =>
                          _media.downloads.entries[t.id]?.state ==
                          QuranDownloadState.complete,
                    ),
                  )
                  .length;
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                itemCount: surahs.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: p.paleTeal,
                            borderRadius: BorderRadius.circular(23),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _kt(
                                        context,
                                        'القارئ الحالي',
                                        'Current reciter',
                                      ),
                                      style: TextStyle(color: p.muted),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      reciter.localizedName(context),
                                      style: const TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _kt(
                                        context,
                                        '$finished من ${available.length} سورة',
                                        '$finished of ${available.length} surahs',
                                      ),
                                      style: TextStyle(color: p.muted),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: _kt(
                                  context,
                                  'تغيير القارئ',
                                  'Change reciter',
                                ),
                                onPressed: _chooseReciter,
                                icon: Icon(Icons.swap_horiz, color: accent),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          _selected.isEmpty
                              ? _kt(
                                  context,
                                  'لم يتم تحديد أي سورة',
                                  'No surahs selected',
                                )
                              : _kt(
                                  context,
                                  'تم تحديد ${_selected.length} سورة',
                                  '${_selected.length} surahs selected',
                                ),
                          style: TextStyle(color: p.muted),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _busy || _selected.isEmpty
                              ? null
                              : () => _enqueue(reciter, _selected),
                          icon: const Icon(Icons.download),
                          label: Text(
                            _kt(context, 'تحميل المحدد', 'Download selected'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _enqueue(
                                  reciter,
                                  available.map((s) => s.id),
                                ),
                          icon: const Icon(Icons.download_outlined),
                          label: Text(
                            _kt(context, 'تحميل الكل', 'Download all'),
                          ),
                        ),
                        if (_error ?? _media.downloads.storageError
                            case final error?)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              error,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _kt(context, 'السور', 'Surahs'),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                if (_selected.length == available.length) {
                                  _selected.clear();
                                } else {
                                  _selected.addAll(available.map((s) => s.id));
                                }
                              }),
                              child: Text(
                                _selected.length == available.length
                                    ? _kt(
                                        context,
                                        'إلغاء التحديد',
                                        'Clear selection',
                                      )
                                    : _kt(context, 'تحديد الكل', 'Select all'),
                              ),
                            ),
                          ],
                        ),
                        const Divider(),
                      ],
                    );
                  }
                  final surah = surahs[index - 1];
                  final tracks = _tracks(reciter, surah.id);
                  final entries = tracks
                      .map((t) => _media.downloads.entries[t.id])
                      .whereType<QuranDownload>()
                      .toList();
                  final complete =
                      tracks.isNotEmpty &&
                      entries.length == tracks.length &&
                      entries.every(
                        (e) => e.state == QuranDownloadState.complete,
                      );
                  final active = entries.any(
                    (e) =>
                        e.state == QuranDownloadState.downloading ||
                        e.state == QuranDownloadState.queued,
                  );
                  final failed = entries.any(
                    (e) => e.state == QuranDownloadState.failed,
                  );
                  final paused = entries.any(
                    (e) => e.state == QuranDownloadState.paused,
                  );
                  final received = entries.fold<int>(
                    0,
                    (n, e) => n + e.received,
                  );
                  final total = entries.fold<int>(0, (n, e) => n + e.total);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _selected.contains(surah.id),
                            onChanged: tracks.isEmpty
                                ? null
                                : (v) => setState(() {
                                    if (v == true) {
                                      _selected.add(surah.id);
                                    } else {
                                      _selected.remove(surah.id);
                                    }
                                  }),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_progressNumber(context, surah.id)}. ${surah.localizedName(context)}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    _kt(
                                      context,
                                      'عدد الآيات: ${_progressNumber(context, surah.ayahCount)}',
                                      '${surah.ayahCount} verses',
                                    ),
                                    style: TextStyle(
                                      color: p.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (active || paused || failed) ...[
                                    const SizedBox(height: 7),
                                    if (active)
                                      LinearProgressIndicator(
                                        value: total > 0
                                            ? (received / total).clamp(0, 1)
                                            : null,
                                      ),
                                    Text(
                                      failed
                                          ? _kt(
                                              context,
                                              'تعذّر التحميل',
                                              'Download failed',
                                            )
                                          : paused
                                          ? _kt(
                                              context,
                                              'متوقف مؤقتًا',
                                              'Paused',
                                            )
                                          : _kt(
                                              context,
                                              'جارٍ التحميل',
                                              'Downloading',
                                            ),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: p.muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (complete)
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Icon(Icons.check_circle, color: accent),
                            )
                          else if (active)
                            IconButton(
                              tooltip: _kt(context, 'إيقاف مؤقت', 'Pause'),
                              icon: const Icon(Icons.pause_circle_outline),
                              onPressed: () => _media.downloads.pauseAll(
                                tracks.map((t) => t.id).toList(),
                              ),
                            )
                          else
                            TextButton(
                              onPressed: _busy || tracks.isEmpty
                                  ? null
                                  : () => _enqueue(reciter, [surah.id]),
                              child: Text(
                                failed || paused
                                    ? _kt(context, 'استئناف', 'Resume')
                                    : _kt(context, 'تحميل', 'Download'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
