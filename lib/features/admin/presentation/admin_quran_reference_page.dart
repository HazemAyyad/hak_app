import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../quran/data/quran_repository.dart';

/// Administrative reference browser. The bundled Quran text is never editable.
class AdminQuranReferencePage extends StatefulWidget {
  const AdminQuranReferencePage({super.key, this.repository});
  final QuranRepository? repository;
  @override
  State<AdminQuranReferencePage> createState() =>
      _AdminQuranReferencePageState();
}

class _AdminQuranReferencePageState extends State<AdminQuranReferencePage> {
  QuranRepository? _repository;
  String? _error;
  String _query = '';
  int? _surah;
  bool _english(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en';
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final repository = widget.repository ?? await QuranRepository.load();
      if (mounted) setState(() => _repository = repository);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'تعذّر فتح المرجع المرفق / Unable to load Quran reference',
        );
      }
    }
  }

  List<QuranVerse> _verses() {
    final repository = _repository!;
    final query = _query.trim().replaceAllMapped(
      RegExp('[٠-٩]'),
      (m) => '${m[0]!.codeUnitAt(0) - 0x660}',
    );
    if (RegExp(r'^\d{1,3}:\d{1,3}$').hasMatch(query)) {
      final verse = repository.byKey[query];
      return verse == null || _surah != null && verse.surah != _surah
          ? []
          : [verse];
    }
    return query.isNotEmpty
        ? repository.search(query, surahId: _surah)
        : _surah == null
        ? repository.verses
        : repository.surahVerses(_surah!);
  }

  void _source() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _english(ctx) ? 'Bundled Quran reference' : 'مرجع القرآن المرفق',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            SelectableText(
              '${_repository!.sourceUrl}\n\n${_repository!.license}\n\n${_repository!.version}',
            ),
          ],
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final english = _english(context), repository = _repository;
    final verses = repository == null ? <QuranVerse>[] : _verses();
    return Scaffold(
      appBar: AppBar(
        title: Text(english ? 'Quran reference' : 'مرجع السور والآيات'),
        actions: [
          if (repository != null)
            IconButton(
              onPressed: _source,
              tooltip: english ? 'Source and license' : 'المصدر والترخيص',
              icon: const Icon(Icons.info_outline),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            Padding(padding: const EdgeInsets.all(20), child: Text(_error!)),
          if (repository == null && _error == null)
            const LinearProgressIndicator(),
          if (repository != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    english
                        ? '114 surahs · 6,236 verses · Read-only canonical text'
                        : '١١٤ سورة · ٦٢٣٦ آية · النص القرآني مرجع محمي من التعديل',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('admin-quran-search'),
                    decoration: InputDecoration(
                      labelText: english
                          ? 'Search text or reference (2:255)'
                          : 'ابحث بالنص أو مرجع الآية (2:255)',
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  DropdownButtonFormField<int>(
                    key: const ValueKey('admin-quran-surah'),
                    initialValue: _surah,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: english ? 'Surah' : 'السورة',
                    ),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(english ? 'All surahs' : 'كل السور'),
                      ),
                      for (final surah in repository.surahs)
                        DropdownMenuItem(
                          value: surah.id,
                          child: Text(
                            '${surah.id}. ${surah.name} (${surah.ayahCount})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _surah = value),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${english ? 'Results' : 'عدد الآيات'}: ${verses.length}',
                  ),
                ],
              ),
            ),
            Expanded(
              child: verses.isEmpty
                  ? Center(
                      child: Text(
                        english ? 'No matching verses' : 'لا توجد آيات مطابقة',
                      ),
                    )
                  : ListView.builder(
                      key: ValueKey('$_surah|$_query'),
                      padding: const EdgeInsets.all(16),
                      itemCount: verses.length,
                      itemBuilder: (context, index) {
                        final verse = verses[index];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${repository.surah(verse.surah).name} · ${verse.key}',
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(text: verse.key),
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                english
                                                    ? 'Reference copied'
                                                    : 'نُسخ مرجع الآية',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                      tooltip: english
                                          ? 'Copy reference'
                                          : 'نسخ مرجع الآية',
                                      icon: const Icon(Icons.copy_outlined),
                                    ),
                                  ],
                                ),
                                SelectableText(
                                  verse.text,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    fontFamily: 'UthmanicHafs',
                                    fontSize: 25,
                                    height: 1.9,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  english
                                      ? 'Page ${verse.page} · Juz ${verse.juz}'
                                      : 'صفحة ${verse.page} · الجزء ${verse.juz}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
