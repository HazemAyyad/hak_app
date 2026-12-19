import 'dart:async';

import 'package:flutter/material.dart';

import '../core/localization/app_localization.dart';
import '../features/prayer/data/prayer_alert.dart';
import 'offline_content.dart';

String offlineLabel(BuildContext context, String ar, String en, String tr) =>
    switch (LocalizationScope.maybeOf(context)?.language.locale.languageCode ??
    Localizations.localeOf(context).languageCode) {
      'ar' => ar,
      'tr' => tr,
      _ => en,
    };

void openOfflineDownloads(BuildContext context) {
  Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => const OfflineDownloadsPage()));
}

class OfflineDownloadsPage extends StatefulWidget {
  const OfflineDownloadsPage({this.onContinue, super.key});
  final Future<void> Function()? onContinue;

  @override
  State<OfflineDownloadsPage> createState() => _OfflineDownloadsPageState();
}

class _OfflineDownloadsPageState extends State<OfflineDownloadsPage> {
  final content = OfflineContent.instance;
  final packs = <OfflinePack>{};
  final voices = <String>{};
  late Future<void> loading;
  bool continuing = false;
  bool get onboarding => widget.onContinue != null;

  @override
  void initState() {
    super.initState();
    loading = content.initialize();
    unawaited(content.adhan.initialize());
  }

  String label(String ar, String en, String tr) =>
      offlineLabel(context, ar, en, tr);

  String size(int bytes) =>
      '${(bytes / 1000000).toStringAsFixed(1)} ${label('م.ب', 'MB', 'MB')}';

  String packName(OfflinePack pack) => switch (pack) {
    OfflinePack.mushaf => label(
      'المصحف المصوّر',
      'Mushaf pages',
      'Mushaf sayfaları',
    ),
    OfflinePack.dhikr => label(
      'تسجيلات الأذكار',
      'Dhikr recordings',
      'Zikir kayıtları',
    ),
  };

  Future<void> complete({required bool download}) async {
    if (continuing) return;
    setState(() => continuing = true);
    if (download) {
      for (final pack in packs) {
        unawaited(content.download(pack));
      }
      unawaited(
        content.downloadVoices(
          nusukAdhanVoices.where((voice) => voices.contains(voice.id)),
        ),
      );
    }
    await widget.onContinue!();
  }

  Widget packRow(OfflinePack pack) {
    final done = content.ready(pack);
    final busy = content.busy(pack);
    final failed = content.failed.contains(pack);
    final total = content.bytes(pack);
    final subtitle = busy
        ? LinearProgressIndicator(
            value: total == 0 ? null : content.completed(pack) / total,
          )
        : Text(
            failed
                ? label(
                    'تعذّر التنزيل. أعد المحاولة.',
                    'Download failed. Try again.',
                    'İndirme başarısız. Tekrar deneyin.',
                  )
                : done
                ? label(
                    'جاهز بدون إنترنت',
                    'Available offline',
                    'Çevrimdışı hazır',
                  )
                : size(total),
          );
    if (onboarding && !done && !busy) {
      return CheckboxListTile(
        value: packs.contains(pack),
        onChanged: (selected) => setState(() {
          selected == true ? packs.add(pack) : packs.remove(pack);
        }),
        title: Text(packName(pack)),
        subtitle: subtitle,
      );
    }
    return ListTile(
      title: Text(packName(pack)),
      subtitle: subtitle,
      trailing: onboarding || busy
          ? null
          : IconButton(
              tooltip: done
                  ? label('حذف التنزيل', 'Remove download', 'İndirmeyi kaldır')
                  : label('تنزيل', 'Download', 'İndir'),
              onPressed: () =>
                  done ? content.remove(pack) : content.download(pack),
              icon: Icon(done ? Icons.delete_outline : Icons.download_outlined),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        label(
          'التنزيلات للاستخدام بدون إنترنت',
          'Offline downloads',
          'Çevrimdışı indirmeler',
        ),
      ),
    ),
    body: FutureBuilder<void>(
      future: loading,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: Listenable.merge([content, content.adhan]),
        builder: (context, _) {
          final loaded =
              snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError;
          final total =
              packs.fold<int>(
                0,
                (sum, pack) =>
                    sum + content.bytes(pack) - content.completed(pack),
              ) +
              nusukAdhanVoices
                  .where((voice) => voices.contains(voice.id))
                  .fold<int>(0, (sum, voice) => sum + voice.downloadBytes);
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (onboarding)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          label(
                            'شو بتحب تنزّل للاستخدام بدون إنترنت؟',
                            'What would you like to download for offline use?',
                            'Çevrimdışı kullanım için neleri indirmek istersiniz?',
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    if (loaded)
                      for (final pack in OfflinePack.values) packRow(pack)
                    else if (snapshot.hasError)
                      TextButton(
                        onPressed: () =>
                            setState(() => loading = content.initialize()),
                        child: Text(
                          label('إعادة المحاولة', 'Try again', 'Tekrar dene'),
                        ),
                      )
                    else
                      const LinearProgressIndicator(),
                    ExpansionTile(
                      initiallyExpanded: !onboarding,
                      title: Text(
                        label(
                          'أصوات المؤذنين',
                          'Muezzin voices',
                          'Müezzin sesleri',
                        ),
                      ),
                      subtitle: Text(
                        label(
                          'المؤذن الافتراضي جاهز بدون إنترنت',
                          'The default muezzin is available offline',
                          'Varsayılan müezzin çevrimdışı hazır',
                        ),
                      ),
                      children: [
                        for (final voice in nusukAdhanVoices)
                          Builder(
                            builder: (context) {
                              final bundled =
                                voice.id == defaultAdhanVoiceId;
                              final done =
                                  bundled ||
                                  content.adhan.downloaded.contains(voice.id);
                              final busy =
                                  content.adhan.downloading == voice.id;
                              final title = Text(
                                label(
                                  voice.name,
                                  voice.englishName ?? voice.name,
                                  voice.englishName ?? voice.name,
                                ),
                              );
                              if (onboarding && !done && !busy) {
                                return CheckboxListTile(
                                  title: title,
                                  subtitle: Text(size(voice.downloadBytes)),
                                  value: voices.contains(voice.id),
                                  onChanged: (selected) => setState(() {
                                    selected == true
                                        ? voices.add(voice.id)
                                        : voices.remove(voice.id);
                                  }),
                                );
                              }
                              return ListTile(
                                title: title,
                                subtitle: busy
                                    ? LinearProgressIndicator(
                                        value: content.adhan.progress,
                                      )
                                    : Text(
                                        done
                                            ? label(
                                                'جاهز بدون إنترنت',
                                                'Available offline',
                                                'Çevrimdışı hazır',
                                              )
                                            : size(voice.downloadBytes),
                                      ),
                                trailing: onboarding || bundled || busy
                                    ? null
                                    : IconButton(
                                        tooltip: done
                                            ? label(
                                                'حذف التنزيل',
                                                'Remove download',
                                                'İndirmeyi kaldır',
                                              )
                                            : label(
                                                'تنزيل',
                                                'Download',
                                                'İndir',
                                              ),
                                        onPressed:
                                            content.adhan.downloading != null
                                            ? null
                                            : () => done
                                                  ? content.adhan
                                                        .removeDownload(voice)
                                                  : content.adhan.download(
                                                      voice,
                                                    ),
                                        icon: Icon(
                                          done
                                              ? Icons.delete_outline
                                              : Icons.download_outlined,
                                        ),
                                      ),
                              );
                            },
                          ),
                      ],
                    ),
                    if (content.adhan.error case final error?)
                      ListTile(title: Text(error)),
                  ],
                ),
              ),
              if (onboarding)
                SafeArea(
                  minimum: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: continuing
                            ? null
                            : () => complete(download: false),
                        child: Text(label('لاحقًا', 'Later', 'Daha sonra')),
                      ),
                      FilledButton(
                        onPressed: continuing || total == 0
                            ? null
                            : () => complete(download: true),
                        child: Text(
                          '${label('تنزيل المحدد', 'Download selected', 'Seçilenleri indir')} · ${size(total)}',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
