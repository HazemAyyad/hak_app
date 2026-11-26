part of 'religious_host.dart';

class _RamadanDaysPage extends StatelessWidget {
  const _RamadanDaysPage({required this.host});
  final ReligiousHostState host;
  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.zero,
    children: [
      ReligiousHeader(
        title: context.religiousLabel('الأدعية الرمضانية'),
        subtitle: context.religiousLabel('القرآن والدعاء في أيام الشهر'),
        image: 'medina',
        light: true,
        onBack: host.back,
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          host.catalog.ramadanDaysNote,
          textDirection: contentTextDirection(host.catalog.ramadanDaysNote),
          style: rText(context, 12, color: ReligiousColors(context).muted),
        ),
      ),
      for (var day = 1; day <= 30; day++)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: ReligiousCard(
            onTap: host.catalog.byId.containsKey(host.catalog.ramadanDays[day])
                ? () => host.openItem(
                    host.catalog.byId[host.catalog.ramadanDays[day]]!,
                  )
                : null,
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppPalette.of(context).paleTeal,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    religiousNumber(context, day),
                    style: rText(context, 20, weight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(
                          'religious.day',
                          args: {'day': religiousNumber(context, day)},
                        ),
                        style: rText(context, 14, weight: FontWeight.w800),
                      ),
                      Text(
                        host
                                .catalog
                                .byId[host.catalog.ramadanDays[day]]
                                ?.title ??
                            context.religiousLabel(
                              'لا يوجد مقترح منشور لهذا اليوم',
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: rText(context, 12),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_left,
                  textDirection: TextDirection.ltr,
                  color: rAccent(context),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 110),
    ],
  );
}

class _HadithLibraryPage extends StatefulWidget {
  const _HadithLibraryPage({required this.host});
  final ReligiousHostState host;
  @override
  State<_HadithLibraryPage> createState() => _HadithLibraryPageState();
}

class _HadithLibraryPageState extends State<_HadithLibraryPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _repo = SahihHadithRepository.instance;
  List<Map<String, dynamic>> _index = [];
  final _items = <ReligiousItem>[];
  List<Map<String, dynamic>> _matches = [];
  bool _busy = true;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _scroll.addListener(_nearEnd);
    _initialize();
  }

  void _nearEnd() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 700) _next();
  }

  Future<void> _initialize() async {
    try {
      final data = await _repo.index();
      if (!mounted) return;
      _index = (data['items'] as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      _reset();
    } catch (_) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = 'تعذّر تحميل فهرس الأحاديث';
        });
    }
  }

  void _reset() {
    _generation++;
    final needle = normalizeQuranSearch(_search.text);
    _matches = _index
        .where(
          (row) =>
              widget.host.catalog.byId.containsKey(row['id']) &&
              (needle.isEmpty ||
                  normalizeQuranSearch(
                    '${row['search']} ${row['source']}',
                  ).contains(needle)),
        )
        .toList();
    setState(() {
      _items.clear();
      _busy = false;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _next();
  }

  Future<void> _next() async {
    if (_busy || _items.length >= _matches.length) return;
    final generation = _generation;
    final rows = _matches.skip(_items.length).take(20).toList();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final items = await Future.wait(
        rows.map((row) async {
          final editorial = widget.host.catalog.byId[row['id']];
          return editorial != null && editorial.text.isNotEmpty
              ? editorial
              : await _repo.item(row['id'] as String);
        }),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(items);
        for (final item in items) {
          widget.host.catalog.byId[item.id] = item;
        }
        _busy = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nearEnd();
      });
    } catch (_) {
      if (mounted && generation == _generation)
        setState(() {
          _busy = false;
          _error = 'تعذّر تحميل الدفعة؛ أعد المحاولة';
        });
    }
  }

  @override
  void dispose() {
    _generation++;
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    controller: _scroll,
    padding: const EdgeInsets.only(bottom: 110),
    itemCount: _items.length + 2,
    itemBuilder: (context, index) {
      if (index == 0)
        return Column(
          children: [
            ReligiousHeader(
              title: 'الأحاديث النبوية',
              subtitle: 'أحاديث من صحيحي البخاري ومسلم',
              image: 'reading',
              onBack: widget.host.back,
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  ReligiousSearch(
                    controller: _search,
                    hint: 'ابحث في الأحاديث…',
                    onChanged: (_) => _reset(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'موسوعة الأحاديث النبوية HadeethEnc • مجموعة مختارة من الصحيحين، وليست كامل الكتابين',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text('${_items.length} من ${_matches.length}'),
                ],
              ),
            ),
          ],
        );
      if (index == _items.length + 1)
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: _busy
                ? const CircularProgressIndicator()
                : _error != null
                ? TextButton(
                    onPressed: _index.isEmpty ? _initialize : _next,
                    child: Text(_error!),
                  )
                : _matches.isEmpty
                ? const Text('لا توجد أحاديث مطابقة')
                : _items.length < _matches.length
                ? TextButton(
                    onPressed: _next,
                    child: Text(
                      context.tr(
                        'requested.loadMore',
                        fallback: 'تحميل المزيد',
                      ),
                    ),
                  )
                : Text(
                    context.tr(
                      'requested.hadithEnd',
                      fallback: 'وصلت إلى نهاية الأحاديث',
                    ),
                  ),
          ),
        );
      final item = _items[index - 1];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ReligiousCard(
          margin: const EdgeInsets.only(bottom: 10),
          onTap: () => widget.host._push(
            _ReligiousDetailsPage(
              host: widget.host,
              item: item,
              hadithTabs: true,
            ),
            '/religious/hadith/${item.id}',
          ),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              item.displayTitle(context),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(item.displaySource(context)),
            trailing: const Icon(Icons.chevron_left),
          ),
        ),
      );
    },
  );
}
