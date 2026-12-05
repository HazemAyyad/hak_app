part of 'progress_page.dart';

String _readerLabel(BuildContext context, String ar, String en) =>
    (LocalizationScope.maybeOf(context)?.language.code ?? 'ar') == 'ar'
    ? ar
    : en;

class _KhatmaReader extends StatefulWidget {
  const _KhatmaReader({
    required this.c,
    required this.k,
    required this.verse,
    this.portion,
    this.portionNumber,
  });
  final ProgressController c;
  final QuranKhatma k;
  final QuranVerse verse;
  final KhatmaPortion? portion;
  final int? portionNumber;
  @override
  State<_KhatmaReader> createState() => _KhatmaReaderState();
}

class _KhatmaReaderState extends State<_KhatmaReader> {
  late final KhatmaPortion _portion;
  late final int _number;
  late final List<QuranVerse> _verses;
  late QuranVerse _selected, _visibleVerse;
  late KhatmaReaderPreferences _prefs;
  final _items = ItemScrollController();
  final _positions = ItemPositionsListener.create();
  final Map<(int, bool), Future<MushafPageData>> _pages = {};
  String? _saved;
  int _visibleSurah = 1;
  int? _audioSession;
  bool _busy = false, _canLeave = false, _leaving = false;
  QuranController get _quran => widget.c.activity.quran;
  QuranKhatma? get _current =>
      widget.c.khatmas.where((k) => k.id == widget.k.id).firstOrNull;
  bool get _valid =>
      widget.c.available &&
      _current?.activeEpoch == widget.k.activeEpoch &&
      _current?.archived != true;

  @override
  void initState() {
    super.initState();
    final plan = khatmaPlan(widget.k);
    final index = plan.indexWhere(
      (p) => widget.verse.page >= p.first && widget.verse.page <= p.last,
    );
    _portion =
        widget.portion ??
        (index >= 0
            ? plan[index]
            : KhatmaPortion(
                widget.k.startDate,
                widget.k.firstPage,
                widget.k.lastPage,
              ));
    _number = widget.portionNumber ?? (index >= 0 ? index + 1 : 1);
    _verses = widget.c.repository.verses
        .where((v) => v.page >= _portion.first && v.page <= _portion.last)
        .toList(growable: false);
    _selected = _verses.firstWhere(
      (v) => v.key == widget.verse.key,
      orElse: () => _verses.first,
    );
    _visibleVerse = _selected;
    _visibleSurah = _selected.surah;
    _saved = widget.c.lastRead(widget.k)?.key;
    _prefs = KhatmaReaderPreferences.load(_quran.preferences, widget.c.scope);
    _positions.itemPositions.addListener(_visibleChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_showInitialHelp());
    });
  }

  Future<void> _showInitialHelp() async {
    if (!mounted || !_valid || widget.c.lastRead(_current!) != null) return;
    final preferences = _quran.preferences;
    final key = KhatmaReaderPreferences.helpSeenKey(
      widget.c.scope,
      widget.k.id,
    );
    if (preferences?.get(key) == true) return;
    // Present above the rendered verses. Showing this example never records
    // reading progress; its flag belongs only to this account and plan.
    final dialog = _help();
    try {
      await preferences?.setBool(key, true);
    } catch (_) {
      // A preference write failure must not interrupt the reading tutorial.
    }
    await dialog;
  }

  @override
  void dispose() {
    _positions.itemPositions.removeListener(_visibleChanged);
    super.dispose();
  }

  void _visibleChanged() {
    if (!mounted || _prefs.mushafPages) return;
    final positions =
        _positions.itemPositions.value
            .where((p) => p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1)
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (positions.isEmpty || positions.first.index >= _verses.length) return;
    _visibleVerse = _verses[positions.first.index];
    final surah = _visibleVerse.surah;
    if (_visibleSurah != surah) setState(() => _visibleSurah = surah);
  }

  void _toggleReadingLayout() {
    final showPages = !_prefs.mushafPages;
    setState(() {
      if (showPages && _visibleVerse.page != _selected.page) {
        _selected = _visibleVerse;
      }
      _visibleVerse = _selected;
      _visibleSurah = _selected.surah;
      _prefs = _prefs.copyWith(mushafPages: showPages);
    });
    unawaited(_prefs.save(_quran.preferences, widget.c.scope));
  }

  void _selectPageVerse(QuranVerse verse) => setState(() {
    _selected = verse;
    _visibleSurah = verse.surah;
  });

  void _turnPage(int page) =>
      _selectPageVerse(_verses.firstWhere((verse) => verse.page == page));

  Future<void> _savePlace(QuranVerse verse) async {
    if (_busy || !_valid || !_verses.any((v) => v.key == verse.key)) return;
    setState(() {
      _busy = true;
      _selected = verse;
    });
    await widget.c.confirmRead(
      widget.k.id,
      verse,
      expectedEpoch: widget.k.activeEpoch,
    );
    if (!mounted) return;
    var saved = false;
    setState(() {
      _busy = false;
      if (_valid && widget.c.error == null) {
        final read = widget.c.lastRead(_current!);
        if (read != null &&
            widget.c.verseIndex(read) >= widget.c.verseIndex(verse)) {
          _saved = read.key;
          saved = true;
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          context.progressLabel(
            widget.c.error ??
                (saved
                    ? (_saved == verse.key
                          ? 'حُفظ تقدمك'
                          : _readerLabel(
                              context,
                              'هذه الآية مقروءة، مكان توقّفك محفوظ',
                              'This verse is already read. Your stopping place is saved.',
                            ))
                    : 'تعذّر حفظ التقدم'),
          ),
        ),
      ),
    );
  }

  Future<void> _leave() async {
    if (_canLeave || _leaving || !mounted) return;
    _leaving = true;
    if (_saved != _selected.key && !await _exitWarning()) {
      _leaving = false;
      return;
    }
    if (!mounted) return;
    setState(() => _canLeave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<bool> _exitWarning() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(_readerLabel(context, 'تنبيه', 'Notice')),
          content: Text(
            _prefs.mushafPages
                ? context.tr('khatma.pageSaveHelp')
                : _readerLabel(
                    context,
                    'لم تقم بحفظ الآية التي وصلت إليها حاليًا!\nيرجى النقر المزدوج على أي آية لتعيينها كآية حالية.',
                    'You have not saved the verse you have reached!\nDouble-tap any verse to set it as your current verse.',
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(
                _readerLabel(context, 'تأكيد الخروج', 'Confirm exit'),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(_readerLabel(context, 'العودة', 'Return')),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _finish({required bool next}) async {
    if (_busy || !_valid) return;
    final last = _verses.last;
    await _savePlace(last);
    if (!mounted || !_valid || widget.c.error != null) return;
    final read = widget.c.lastRead(_current!);
    if (read == null ||
        widget.c.repository.verses.indexOf(read) <
            widget.c.repository.verses.indexOf(last)) {
      return;
    }
    final current = _current!;
    final plan = khatmaPlan(_current!);
    final following = plan
        .where((p) => p.pages > 0 && p.first > _portion.last)
        .firstOrNull;
    setState(() => _canLeave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_valid) return;
      if (!next || following == null) {
        Navigator.pop(context);
      } else {
        final first = widget.c.repository.verses.firstWhere(
          (v) => v.page >= following.first,
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (_) => _KhatmaReader(
              c: widget.c,
              k: current,
              verse: first,
              portion: following,
              portionNumber: plan.indexOf(following) + 1,
            ),
          ),
        );
      }
    });
  }

  Future<void> _play({QuranVerse? only}) async {
    if (!_valid) return;
    final media = _quran.audio;
    if (only == null &&
        _audioSession == media.playbackSession &&
        media.ownsPlayback &&
        (media.playing || media.buffering)) {
      await media.toggle();
      return;
    }
    try {
      await media.initialize();
      if (!mounted || !_valid) return;
      final reciter = media.selection(verse: true);
      final index = _verses.indexWhere((v) => v.key == (only ?? _selected).key);
      final verses = only == null
          ? _verses.skip(index < 0 ? 0 : index)
          : [only];
      await media.playTracks([
        for (final verse in verses)
          reciter.track(widget.c.repository, verse.surah, ayah: verse.ayah),
      ]);
      if (mounted) setState(() => _audioSession = media.playbackSession);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _readerLabel(
                context,
                'تعذّر تشغيل التلاوة، حاول مجددًا',
                'Unable to play recitation. Try again.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _help() => showDialog<void>(
    context: context,
    useRootNavigator: false,
    builder: (dialog) => AlertDialog(
      title: Text(
        _readerLabel(context, 'احفظ مكان توقّفك', 'Save your stopping place'),
      ),
      content: _prefs.mushafPages
          ? Text(context.tr('khatma.pageSaveHelp'))
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _KhatmaHelpDemo(),
                  const SizedBox(height: 18),
                  Text(
                    _readerLabel(
                      context,
                      'اضغط مرتين بسرعة على الآية التي توقفت عندها، وسيحفظها التطبيق لتكمل منها لاحقاً.',
                      'Double-tap the verse where you stopped to save your place for later.',
                    ),
                  ),
                  const SizedBox(height: 20),
                  for (final (n, ar, en) in [
                    (1, 'اقرأ وردك كالمعتاد', 'Read your portion as usual'),
                    (
                      2,
                      'اضغط مرتين على آخر آية قرأتها',
                      'Double-tap the last verse you read',
                    ),
                    (
                      3,
                      'ستتلوّن الآية، وهذا يعني أنها حُفظت',
                      'The saved verse will be highlighted',
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 13,
                            child: Text(
                              '$n',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_readerLabel(context, ar, en))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(_readerLabel(context, 'فهمت', 'Got it')),
        ),
      ],
    ),
  );

  Future<void> _tools(QuranVerse verse) async {
    if (!_valid) return;
    setState(() => _selected = verse);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  '${widget.c.repository.surah(verse.surah).localizedName(context)} · ${_progressNumber(context, verse.ayah)}',
                ),
                subtitle: Text(
                  verse.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    fontFamily: 'UthmanicHafs',
                    fontSize: 19,
                  ),
                ),
              ),
              ListTile(
                leading: Icon(
                  _quran.bookmarks.containsKey(verse.key)
                      ? Icons.bookmark_remove_outlined
                      : Icons.bookmark_add_outlined,
                ),
                title: Text(
                  _readerLabel(
                    context,
                    _quran.bookmarks.containsKey(verse.key)
                        ? 'إزالة العلامة المرجعية'
                        : 'إضافة علامة مرجعية',
                    _quran.bookmarks.containsKey(verse.key)
                        ? 'Remove bookmark'
                        : 'Add bookmark',
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  _quran.toggleBookmark(verse.key);
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_play),
                title: Text(
                  _readerLabel(
                    context,
                    'ابدأ القراءة من هذه الآية',
                    'Start reading from this verse',
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  unawaited(_play());
                },
              ),
              ListTile(
                leading: const Icon(Icons.play_arrow),
                title: Text(_readerLabel(context, 'اقرأ الآية', 'Read verse')),
                onTap: () {
                  Navigator.pop(sheet);
                  unawaited(_play(only: verse));
                },
              ),
              ListTile(
                leading: const Icon(Icons.repeat),
                title: Text(
                  _readerLabel(context, 'تكرار الآية', 'Repeat verse'),
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  unawaited(_repeat(verse));
                },
              ),
              ListTile(
                leading: const Icon(Icons.auto_stories_outlined),
                title: Text(context.quranLabel('تفسير الآية')),
                onTap: () {
                  Navigator.pop(sheet);
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          QuranExplanation(controller: _quran, verse: verse),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: Text(_readerLabel(context, 'نسخ', 'Copy')),
                onTap: () {
                  Navigator.pop(sheet);
                  unawaited(Clipboard.setData(ClipboardData(text: verse.text)));
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: Text(_readerLabel(context, 'شارك', 'Share')),
                onTap: () {
                  Navigator.pop(sheet);
                  unawaited(
                    chooseContentShare(
                      context,
                      ShareCardContent.quran(widget.c.repository, [verse.key]),
                      repository: widget.c.repository,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _repeat(QuranVerse verse) async {
    final count = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(_readerLabel(context, 'تكرار الآية', 'Repeat verse')),
            ),
            for (final n in [2, 3, 5, 10])
              ListTile(
                title: Text(_readerLabel(context, '$n مرات', '$n times')),
                onTap: () => Navigator.pop(sheet, n),
              ),
          ],
        ),
      ),
    );
    if (!mounted || !_valid || count == null) return;
    try {
      await _quran.audio.playVerse(verse, repeats: count);
      if (mounted) setState(() => _audioSession = _quran.audio.playbackSession);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _readerLabel(
                context,
                'تعذّر تشغيل التلاوة، حاول مجددًا',
                'Unable to play recitation. Try again.',
              ),
            ),
          ),
        );
      }
    }
  }

  void _change(KhatmaReaderPreferences value, StateSetter update) {
    setState(() => _prefs = value);
    update(() {});
    unawaited(value.save(_quran.preferences, widget.c.scope));
  }

  Future<void> _options() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppPalette.of(context).surface,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, update) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .86,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(
                _readerLabel(context, 'خيارات الخط', 'Font options'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _readerLabel(
                  context,
                  'خط القراءة: ${_prefs.font == 'uthmani' ? 'العثماني' : 'شهرزاد'}',
                  'Reading font: ${_prefs.font == 'uthmani' ? 'Uthmani' : 'Scheherazade'}',
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 220,
                child: ListView(
                  key: const ValueKey('khatma-font-options-list'),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final (id, ar, en, family) in [
                      ('uthmani', 'العثماني', 'Uthmani', 'UthmanicHafs'),
                      (
                        'scheherazade',
                        'شهرزاد',
                        'Scheherazade',
                        'ScheherazadeNew',
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                        child: SizedBox(
                          width: 190,
                          child: Material(
                            color: _prefs.font == id
                                ? AppPalette.of(context).paleTeal
                                : AppPalette.of(context).background,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: _prefs.font == id
                                    ? appAccent(
                                        context,
                                        const Color(0xFF2A8C82),
                                      )
                                    : AppPalette.of(context).border,
                                width: _prefs.font == id ? 2 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('khatma-font-$id'),
                              onTap: () =>
                                  _change(_prefs.copyWith(font: id), update),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  children: [
                                    Text(
                                      _readerLabel(context, ar, en),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Expanded(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: SizedBox(
                                          width: 162,
                                          child: Text(
                                            'قُلۡ هُوَ ٱللَّهُ أَحَدٌ ١\nٱللَّهُ ٱلصَّمَدُ ٢',
                                            textDirection: TextDirection.rtl,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontFamily: family,
                                              fontSize: 25,
                                              height: 1.8,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _readerLabel(context, 'حجم الخط', 'Font size'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(_progressNumber(context, _prefs.fontSize.round())),
                ],
              ),
              Slider(
                key: const ValueKey('khatma-font-size'),
                min: 12,
                max: 60,
                divisions: 48,
                value: _prefs.fontSize,
                onChanged: (value) =>
                    _change(_prefs.copyWith(fontSize: value), update),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [Text('12'), Text('60')],
              ),
              const SizedBox(height: 24),
              SwitchListTile(
                key: const ValueKey('khatma-tajweed'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _readerLabel(context, 'اظهار التجويد', 'Show tajweed'),
                ),
                value: _prefs.tajweed,
                onChanged: (v) => _change(_prefs.copyWith(tajweed: v), update),
              ),
              SwitchListTile(
                key: const ValueKey('khatma-page-separators'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _readerLabel(
                    context,
                    'إظهار فواصل الصفحات',
                    'Show page separators',
                  ),
                ),
                value: _prefs.pageSeparators,
                onChanged: (v) =>
                    _change(_prefs.copyWith(pageSeparators: v), update),
              ),
              SwitchListTile(
                key: const ValueKey('khatma-surah-names'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _readerLabel(
                    context,
                    'اظهار اسم السورة اثناء التمرير',
                    'Show surah name while scrolling',
                  ),
                ),
                value: _prefs.surahNames,
                onChanged: (v) =>
                    _change(_prefs.copyWith(surahNames: v), update),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<MushafPageData> _page(QuranVerse verse, bool dark) =>
      _pages.putIfAbsent((verse.page, dark), () async {
        final data = await _quran.content.page(verse.page, widget.c.repository);
        if (dark) {
          await _quran.content.pageFont(
            verse.page,
            appearance: QuranPageFont.dark,
          );
        }
        return data;
      });

  Widget _text(QuranVerse verse, Color ink, bool dark) {
    final style = TextStyle(
      fontFamily: _prefs.fontFamily,
      fontFamilyFallback: const ['AmiriQuran', 'ScheherazadeNew'],
      fontSize: _prefs.fontSize,
      height: 2,
      color: ink,
    );
    Widget unicode() => Text.rich(
      TextSpan(
        children: [
          quranScriptSpan(verse.text, fontFamily: _prefs.fontFamily),
          const TextSpan(text: '\u00a0'),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: QuranAyahOrnament(
              number: _progressNumber(context, verse.ayah),
              size: _prefs.fontSize * 1.4,
              color: ink,
              ink: ink,
            ),
          ),
        ],
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      style: style,
    );
    if (!_prefs.tajweed) return unicode();
    return FutureBuilder<MushafPageData>(
      future: _page(verse, dark),
      builder: (context, snapshot) {
        final words = snapshot.data?.words
            .where((w) => w.key == verse.key)
            .toList();
        if (words == null || words.isEmpty) return unicode();
        return Text(
          words.map((w) => w.glyph).join(' '),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
          style: style.copyWith(
            fontFamily: MushafPageData.fontFor(
              verse.page,
              dark ? QuranPageFont.dark : QuranPageFont.original,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => KeepReadingScreenOn(child: _reader());

  Widget _reader() => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      if (!widget.c.available) return const SizedBox.shrink();
      final p = AppPalette.of(context),
          accent = appAccent(context, const Color(0xFF2A8C82));
      final dark = p.background.computeLuminance() < .2;
      return PopScope<void>(
        canPop: _canLeave,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: Scaffold(
          key: const ValueKey('khatma-reader'),
          backgroundColor: p.background,
          appBar: AppBar(
            backgroundColor: p.surface,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            titleSpacing: 4,
            title: Row(
              textDirection: TextDirection.ltr,
              children: [
                IconButton(
                  tooltip: context.progressLabel('رجوع'),
                  onPressed: _leave,
                  icon: const Icon(
                    Icons.arrow_back,
                    textDirection: TextDirection.ltr,
                  ),
                ),
                Expanded(
                  child: Text(
                    _readerLabel(
                      context,
                      'القسم ${_progressNumber(context, _number)}',
                      'Portion ${_progressNumber(context, _number)}',
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _readerLabel(
                    context,
                    'طريقة حفظ مكان التوقف',
                    'How to save your place',
                  ),
                  onPressed: _help,
                  icon: const Icon(Icons.help_outline),
                ),
                ListenableBuilder(
                  listenable: _quran.audio,
                  builder: (context, _) => IconButton(
                    tooltip: _readerLabel(context, 'تشغيل', 'Play'),
                    onPressed: _valid ? () => _play() : null,
                    icon: Icon(
                      _quran.audio.playing &&
                              _audioSession == _quran.audio.playbackSession
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('khatma-toggle-mushaf'),
                  tooltip: context.tr(
                    _prefs.mushafPages
                        ? 'khatma.showContinuousText'
                        : 'khatma.showMushafPages',
                  ),
                  onPressed: _busy ? null : _toggleReadingLayout,
                  icon: Icon(
                    _prefs.mushafPages
                        ? Icons.subject
                        : Icons.menu_book_outlined,
                  ),
                ),
                IconButton(
                  key: const ValueKey('khatma-reader-options'),
                  tooltip: _readerLabel(
                    context,
                    'خيارات العرض',
                    'Display options',
                  ),
                  onPressed: _options,
                  icon: const Icon(Icons.desktop_windows_outlined),
                ),
              ],
            ),
          ),
          bottomNavigationBar: _prefs.mushafPages && _valid
              ? _mushafActions(context)
              : null,
          body: Column(
            children: [
              if (!_valid)
                MaterialBanner(
                  content: Text(
                    _readerLabel(
                      context,
                      'تغيّرت الختمة. افتح الورد مجددًا لحفظ التقدم.',
                      'This khatma has changed. Reopen the portion to save progress.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: _leave,
                      child: Text(context.progressLabel('رجوع')),
                    ),
                  ],
                ),
              if (_prefs.surahNames)
                Container(
                  key: const ValueKey('khatma-visible-surah'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  color: p.paleTeal,
                  child: Text(
                    widget.c.repository
                        .surah(_visibleSurah)
                        .localizedName(context),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (_prefs.mushafPages)
                Expanded(child: _mushaf(context))
              else
                Expanded(
                  child: ScrollablePositionedList.builder(
                    itemScrollController: _items,
                    itemPositionsListener: _positions,
                    initialScrollIndex: _verses
                        .indexWhere((v) => v.key == _selected.key)
                        .clamp(0, _verses.length - 1),
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    itemCount: _verses.length + 1,
                    itemBuilder: (context, index) {
                      if (index == _verses.length) return _footer(context);
                      final verse = _verses[index],
                          saved = _saved == _verses[index].key;
                      return Column(
                        children: [
                          if (_prefs.pageSeparators &&
                              (index == 0 ||
                                  _verses[index - 1].page != verse.page))
                            Padding(
                              key: ValueKey('khatma-page-${verse.page}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Divider(color: p.border)),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Text(
                                      _readerLabel(
                                        context,
                                        'الصفحة ${_progressNumber(context, verse.page)}',
                                        'Page ${_progressNumber(context, verse.page)}',
                                      ),
                                      style: TextStyle(
                                        color: p.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  Expanded(child: Divider(color: p.border)),
                                ],
                              ),
                            ),
                          Semantics(
                            label:
                                '${verse.text}، ${_readerLabel(context, 'الآية', 'Verse')} ${verse.ayah}',
                            selected: saved,
                            onTap: _valid && !_busy
                                ? () => _savePlace(verse)
                                : null,
                            hint: _readerLabel(
                              context,
                              'اضغط مرتين لحفظ مكان التوقف',
                              'Double-tap to save your place',
                            ),
                            child: Material(
                              key: ValueKey('khatma-verse-${verse.key}'),
                              color: saved
                                  ? accent.withValues(alpha: dark ? .25 : .12)
                                  : Colors.transparent,
                              child: InkWell(
                                onTap: () => setState(() => _selected = verse),
                                // Keep the recognizer while progress listeners rebuild
                                // this row; removing it during a pending double tap can
                                // release the tap arena in the middle of build.
                                onDoubleTap: () {
                                  if (_valid && !_busy) {
                                    unawaited(_savePlace(verse));
                                  }
                                },
                                onLongPress: () => _tools(verse),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    10,
                                    20,
                                    0,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      ExcludeSemantics(
                                        child: _text(verse, p.heading, dark),
                                      ),
                                      const SizedBox(height: 8),
                                      Divider(color: p.border, height: 1),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _mushaf(BuildContext context) {
    final palette = AppPalette.of(context);
    return QuranMushaf(
      content: _quran.content,
      repository: widget.c.repository,
      firstPage: _portion.first,
      lastPage: _portion.last,
      page: _selected.page,
      selected: _selected.key,
      onPage: _turnPage,
      onSelect: _selectPageVerse,
      onOptions: _tools,
      bookmarks: {..._quran.bookmarks.keys, ?_saved},
      direction: _quran.pageDirection,
      paper: palette.background,
      ink: palette.heading,
      showTajweed: _prefs.tajweed,
    );
  }

  Widget _mushafActions(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: TextButton.icon(
            key: const ValueKey('khatma-mushaf-save'),
            onPressed: _busy || _saved == _selected.key
                ? null
                : () => _savePlace(_selected),
            icon: const Icon(Icons.bookmark_add_outlined),
            label: Text(context.tr('khatma.saveStoppingPlace')),
          ),
        ),
        if (_selected.page == _portion.last)
          Expanded(
            child: FilledButton(
              key: const ValueKey('khatma-mushaf-finish'),
              onPressed: _busy ? null : _portionActions,
              child: Text(context.tr('khatma.finishPortion')),
            ),
          ),
      ],
    ),
  );

  Future<void> _portionActions() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: _footer(
          sheet,
          onFinish: (next) {
            Navigator.pop(sheet);
            unawaited(_finish(next: next));
          },
        ),
      ),
    ),
  );

  Widget _footer(BuildContext context, {ValueChanged<bool>? onFinish}) {
    final plan = khatmaPlan(widget.k);
    final hasNext = plan.any((p) => p.pages > 0 && p.first > _portion.last);
    final finish = onFinish ?? (next) => unawaited(_finish(next: next));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Divider(color: AppPalette.of(context).border)),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.of(context).paleTeal,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _kAccent(context).withValues(alpha: .35),
                  ),
                ),
                child: Text(
                  _readerLabel(
                    context,
                    'الصفحة ${_progressNumber(context, _portion.last)}',
                    'Page ${_progressNumber(context, _portion.last)}',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _kAccent(context),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Divider(color: AppPalette.of(context).border)),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const ValueKey('khatma-finish-reading'),
            onPressed: _busy || !_valid ? null : () => finish(false),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.all(18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              _readerLabel(context, 'أتممت القراءة', 'Finished reading'),
            ),
          ),
          if (hasNext) ...[
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('khatma-finish-next'),
              onPressed: _busy || !_valid ? null : () => finish(true),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.all(18),
                backgroundColor: AppPalette.of(context).paleTeal,
                foregroundColor: _kAccent(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                _readerLabel(
                  context,
                  'أتمم وانتقل إلى التالي',
                  'Finish and go to next',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The demonstration only paints an example. It never changes reading progress.
class _KhatmaHelpDemo extends StatefulWidget {
  const _KhatmaHelpDemo();
  @override
  State<_KhatmaHelpDemo> createState() => _KhatmaHelpDemoState();
}

class _KhatmaHelpDemoState extends State<_KhatmaHelpDemo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();
  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = appAccent(context, const Color(0xFF2A8C82));
    final palette = AppPalette.of(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final t = _animation.value;
          final saved = t > .5 && t < .92;
          final tap1 = t >= .21 && t < .31;
          final tap2 = t >= .36 && t < .46;
          final ripple = tap1
              ? (t - .21) / .1
              : tap2
              ? (t - .36) / .1
              : 0.0;
          return Container(
            key: const ValueKey('khatma-double-tap-demo'),
            height: 168,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: palette.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Stack(
              children: [
                Column(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            height: 30,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: i == 1 && saved
                                  ? accent.withValues(alpha: .16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                AnimatedOpacity(
                                  opacity: i == 1 && saved ? 1 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  child: Icon(
                                    Icons.check_circle,
                                    color: accent,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: i == 1 && saved
                                          ? accent
                                          : palette.border,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Container(
                                  width: 25,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: palette.border,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (tap1 || tap2)
                  Positioned(
                    left: 46 - ripple * 13,
                    top: 52 - ripple * 13,
                    child: Container(
                      width: 26 + ripple * 26,
                      height: 26 + ripple * 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accent.withValues(alpha: 1 - ripple),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 40,
                  top: 58 + (tap1 || tap2 ? 3 : 0),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: t < .6 ? 1 : 0,
                    child: Icon(
                      Icons.touch_app_outlined,
                      size: 40,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
