import '../../adhkar/presentation/dhikr_tap_selection.dart';
import 'dart:async';
import 'personal_ruqya_panel.dart';
import '../data/sahih_hadith_repository.dart';
import '../../quran/data/quran_repository.dart' show normalizeQuranSearch;
import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import 'religious_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/device/haq_vibration.dart';
import '../../sharing/share_card.dart';
import '../../../app_appearance.dart';
import '../../../navigation/more_page.dart';
import '../../adhkar/data/adhkar_repository.dart';
import '../../adhkar/data/adhkar_session_controller.dart';
import '../../adhkar/presentation/adhkar_labels.dart';
import '../../../app_experience.dart';
import '../../../app_refresh.dart';
import '../../../app_loading.dart';
import '../../quran/presentation/quran_reader.dart';
import '../../quran/presentation/quran_audio_widgets.dart'
    show chooseAudioTimer, QuranTrackInterfaceLabels;
import '../../quran/presentation/quran_tafsir.dart';
import '../../quran/data/quran_content.dart' show TafsirText;
import '../data/religious_catalog.dart';
import '../data/religious_controller.dart';
import 'religious_widgets.dart';
import '../../../core/localization/content_presentation.dart';
import '../../../core/localization/published_meaning_card.dart';
export 'religious_widgets.dart' show ReligiousNavigationBar;

part 'religious_pages.dart';
part 'religious_details.dart';
part 'religious_moods.dart';
part 'religious_collections.dart';

class ReligiousHost extends StatefulWidget {
  const ReligiousHost({
    super.key,
    required this.controller,
    required this.onClose,
    this.active = true,
    this.initialCategoryAsRoot = false,
    this.initialCategory,
  });
  final ReligiousController controller;
  final VoidCallback onClose;
  final bool active;
  final bool initialCategoryAsRoot;
  final String? initialCategory;
  @override
  State<ReligiousHost> createState() => ReligiousHostState();
}

class ReligiousHostState extends State<ReligiousHost> {
  final navigator = GlobalKey<NavigatorState>();
  ReligiousController get controller => widget.controller;
  ReligiousCatalog get catalog => controller.catalog!;
  bool _requestedRefresh = false;
  NavigatorObserver? _observer;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observer ??= AppExperienceScope.maybeOf(context)?.observer('religious');
  }

  void openCategory(String id) {
    if (['istighfar', 'praise', 'glorification'].contains(id)) {
      _push(_MoodReadingPage(host: this, collectionId: id), '/religious/$id');
      return;
    }
    if (id == 'ramadan-duas') {
      _push(_RamadanDaysPage(host: this), '/religious/ramadan/duas');
      return;
    }
    if (id == 'hadith') {
      _push(_HadithLibraryPage(host: this), '/religious/hadith');
      return;
    }
    if (id == 'feelings') {
      _push(_ReligiousTopicsPage(host: this), '/religious/feelings');
      return;
    }
    if (id == 'favorites') {
      openSaved();
      return;
    }
    if (id == 'personal-adhkar') {
      openSaved(adhkar: true);
      return;
    }
    final category = catalog.byCategory[id];
    if (category == null) return;
    _push(
      _ReligiousCategoryPage(host: this, category: category),
      '/religious/$id',
    );
  }

  Future<void> openItem(ReligiousItem item, {String? shareSection}) async {
    if (item.id.startsWith('sahih-') && item.text.isEmpty) {
      try {
        final loaded = await SahihHadithRepository.instance.item(item.id);
        if (!mounted || !widget.active) return;
        catalog.byId[item.id] = loaded;
        _openLoadedItem(loaded, shareSection: shareSection);
      } catch (_) {
        if (mounted) message(context, 'تعذّر تحميل الحديث؛ أعد المحاولة');
      }
    } else {
      _openLoadedItem(item, shareSection: shareSection);
    }
  }

  void _openLoadedItem(ReligiousItem item, {String? shareSection}) => _push(
    item.type == 'playlist'
        ? _ReligiousListeningPage(host: this, item: item)
        : _ReligiousDetailsPage(
            host: this,
            item: item,
            shareSection: shareSection,
          ),
    '/religious/content/${item.id}',
  );
  void openSaved({bool adhkar = false}) => _push(
    _ReligiousCategoryPage(host: this, saved: !adhkar, adhkar: adhkar),
    adhkar ? '/religious/adhkar' : '/religious/favorites',
  );
  final _openPages = <String>{};
  void _push(Widget page, String name) {
    final state = navigator.currentState;
    if (state == null || !_openPages.add(name)) return;
    state
        .push(
          page is QuranReader
              ? QuranReadingRoute(
                  settings: RouteSettings(name: name),
                  builder: (_) => page,
                )
              : MaterialPageRoute<void>(
                  settings: RouteSettings(name: name),
                  builder: (_) => page,
                ),
        )
        .whenComplete(() => _openPages.remove(name));
  }

  void back() {
    if (navigator.currentState?.canPop() == true) {
      unawaited(navigator.currentState!.maybePop());
    } else {
      widget.onClose();
    }
  }

  void message(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> copy(BuildContext context, ReligiousItem item) async {
    final translated = item.presentation(context);
    final text = translated == null || item.type == 'quran'
        ? item.copyText
        : item.type == 'name'
        ? '${item.text}\n${translated.preview}'
        : translated.preview;
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      message(context, context.religiousLabel('تم نسخ النص'));
    }
  }

  void share(BuildContext context, ReligiousItem item, {String? section}) {
    final category =
        section ??
        (item.categories.isEmpty
            ? null
            : catalog.byCategory[item.categories.first]?.title);
    final heading = category == null
        ? item.title
        : context.tr(
            'sharing.fromSection',
            fallback: 'من قسم {section}',
            args: {'section': category},
          );
    unawaited(
      chooseContentShare(
        context,
        item.id.startsWith('hisn-')
            ? ShareCardContent.adhkar(item.text, heading: heading)
            : item.verseKeys.isEmpty
            ? ShareCardContent(
                heading: heading,
                text: item.copyText,
                source: item.source,
                attribution: item.sourceUrl,
              )
            : ShareCardContent.quran(
                controller.quran.repository!,
                item.verseKeys,
              ),
        repository: controller.quran.repository,
      ),
    );
  }

  void openQuran(ReligiousItem item, {bool tafsir = false}) {
    if (item.verseKeys.isEmpty) return;
    final verse = controller.quran.repository!.byKey[item.verseKeys.first]!;
    _push(
      tafsir
          ? QuranExplanation(
              controller: controller.quran,
              verse: verse,
              onPlay: controller.quran.audio.playVerse,
            )
          : QuranReader(
              controller: controller.quran,
              verse: verse,
              onFullscreenChanged: (_) {},
            ),
      '/religious/quran/${verse.key}',
    );
  }

  Future<void> play(BuildContext context, ReligiousItem item) async {
    if (controller.activeItem == item.id && controller.media.current != null) {
      await controller.media.toggle();
    } else {
      await controller.play(item);
    }
    if (context.mounted && controller.error != null) {
      message(context, context.religiousLabel(controller.error!));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (controller.loading) {
        return AppLoadingSkeleton(
          label: context.religiousLabel('جارٍ تحميل المحتوى الديني'),
        );
      }
      if (controller.catalog == null) {
        return ReligiousEmpty(
          text: context.religiousLabel(controller.error ?? 'المحتوى غير متاح'),
          action: context.religiousLabel('إعادة المحاولة'),
          onAction: controller.load,
        );
      }
      if (!_requestedRefresh) {
        _requestedRefresh = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(controller.refresh(silent: true));
        });
      }
      return ContentPresentationScope(
        child: ColoredBox(
          color: ReligiousColors(context).background,
          child: PopScope<Object?>(
            canPop: !widget.active,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && widget.active) back();
            },
            child: Navigator(
              key: navigator,
              observers: [?_observer],
              onGenerateInitialRoutes: (_, _) => [
                if (!widget.initialCategoryAsRoot ||
                    (catalog.byCategory[widget.initialCategory] == null &&
                        widget.initialCategory != 'feelings' &&
                        widget.initialCategory != 'personal-adhkar' &&
                        widget.initialCategory != 'favorites' &&
                        widget.initialCategory != 'ramadan-duas'))
                  MaterialPageRoute<void>(
                    builder: (_) => _ReligiousHomePage(host: this),
                  ),
                if (widget.initialCategory != null &&
                    catalog.byCategory[widget.initialCategory] != null &&
                    ![
                      'feelings',
                      'hadith',
                      'ramadan-duas',
                      'istighfar',
                      'praise',
                      'glorification',
                    ].contains(widget.initialCategory))
                  MaterialPageRoute<void>(
                    builder: (_) => _ReligiousCategoryPage(
                      host: this,
                      category: catalog.byCategory[widget.initialCategory],
                      titleOverride:
                          widget.initialCategoryAsRoot &&
                              widget.initialCategory == 'sunnah-daily-life'
                          ? context.tr('feature.dailyDuas')
                          : null,
                    ),
                  ),
                if (widget.initialCategory == 'feelings')
                  MaterialPageRoute<void>(
                    builder: (_) => _ReligiousTopicsPage(host: this),
                  ),
                if ([
                  'istighfar',
                  'praise',
                  'glorification',
                ].contains(widget.initialCategory))
                  MaterialPageRoute<void>(
                    builder: (_) => _MoodReadingPage(
                      host: this,
                      collectionId: widget.initialCategory,
                    ),
                  ),
                if (widget.initialCategory == 'hadith')
                  MaterialPageRoute<void>(
                    builder: (_) => _HadithLibraryPage(host: this),
                  ),
                if (widget.initialCategory == 'ramadan-duas')
                  MaterialPageRoute<void>(
                    builder: (_) => _RamadanDaysPage(host: this),
                  ),
                if (widget.initialCategory == 'favorites')
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        _ReligiousCategoryPage(host: this, saved: true),
                  ),
                if (widget.initialCategory == 'personal-adhkar')
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        _ReligiousCategoryPage(host: this, adhkar: true),
                  ),
              ],
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => _ReligiousHomePage(host: this),
              ),
            ),
          ),
        ),
      );
    },
  );
}

IconData _categoryIcon(String id) => switch (id) {
  'prophetic-duas' => Icons.mosque_outlined,
  'quran-duas' => Icons.menu_book_outlined,
  'friday' => Icons.account_balance_outlined,
  'names' => Icons.auto_awesome_outlined,
  'ruqya' => Icons.shield_outlined,
  'nawawi' => Icons.auto_stories_outlined,
  _ => Icons.groups_outlined,
};

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.host,
    required this.category,
    this.compact = false,
  });
  final ReligiousHostState host;
  final ReligiousCategory category;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final colors = ReligiousColors(context);
    return ReligiousCard(
      padding: EdgeInsets.zero,
      onTap: () {
        if (category.id == 'feelings-shortcut') {
          host._push(_ReligiousTopicsPage(host: host), '/religious/feelings');
        } else if (category.id == 'daily-shortcut') {
          host._push(
            _ReligiousCategoryPage(
              host: host,
              category: host.catalog.byCategory['sunnah-daily-life'],
              titleOverride: context.religiousLabel('أدعية الحياة اليومية'),
            ),
            '/religious/daily-duas',
          );
        } else {
          host.openCategory(category.id);
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              bottom: 0,
              right: compact ? null : 0,
              left: compact ? 0 : null,
              width: compact ? 92 : 72,
              child: Image.asset(rAsset(category.image), fit: BoxFit.cover),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: compact
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    end: compact ? Alignment.centerRight : Alignment.centerLeft,
                    colors: [
                      colors.card.withValues(alpha: 0),
                      colors.card,
                      colors.card,
                    ],
                    stops: const [0, .48, 1],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                5,
                compact ? 9 : 6,
                compact ? 10 : 52,
                compact ? 9 : 6,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (!compact)
                          Icon(
                            _categoryIcon(category.id),
                            size: 17,
                            color: rGold,
                          ),
                        if (!compact) const SizedBox(height: 3),
                        Text(
                          category.interfaceTitle(context),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: rText(
                            context,
                            compact ? 13 : 11,
                            weight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Flexible(
                          child: Text(
                            compact
                                ? context.tr(
                                    'religious.itemCount',
                                    args: {
                                      'count': religiousNumber(
                                        context,
                                        host.catalog
                                            .search(category: category.id)
                                            .length,
                                      ),
                                    },
                                  )
                                : category.interfaceDescription(context),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: rText(
                              context,
                              compact ? 10 : 10,
                              color: colors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.subtle,
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.chevron_left,
                      textDirection: TextDirection.ltr,
                      size: 18,
                      color: colors.heading,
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
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.host,
    required this.item,
    required this.index,
    this.verse = false,
    this.shareSection,
  });
  final ReligiousHostState host;
  final ReligiousItem item;
  final int index;
  final bool verse;
  final String? shareSection;
  @override
  Widget build(BuildContext context) {
    final colors = ReligiousColors(context);
    final canPlay = verse && host.controller.hasAudio(item);
    return ReligiousCard(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      onTap: () => host.openItem(item, shareSection: shareSection),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  tooltip: host.controller.favorites.contains(item.id)
                      ? context.religiousLabel('إزالة من المفضلة')
                      : context.religiousLabel('إضافة إلى المفضلة'),
                  onPressed: () => host.controller.toggleFavorite(item.id),
                  icon: Icon(
                    host.controller.favorites.contains(item.id)
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                    color: rGold,
                    size: 20,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: colors.subtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${item.number > 0 ? item.number : index + 1}',
                    style: rText(context, 9, color: rGold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  verse
                      ? item.text.replaceAll('\n', ' ')
                      : item.displayTitle(context),
                  textDirection: contentTextDirection(
                    verse ? item.text : item.displayTitle(context),
                  ),
                  maxLines: verse ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: verse
                      ? TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 22,
                          color: colors.heading,
                          height: 1.6,
                        )
                      : rText(context, 12, weight: FontWeight.w800),
                ),
                Text(
                  verse
                      ? (item.presentation(context)?.preview ?? item.source)
                      : item.displaySummary(context).isNotEmpty
                      ? item.displaySummary(context)
                      : item.displayText(context).replaceAll('\n', ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      !verse &&
                          item.type == 'quran' &&
                          item.presentation(context) == null
                      ? TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 16,
                          height: 1.5,
                          color: colors.text,
                        )
                      : rText(context, 10, color: colors.text),
                ),
                if (!verse && ['dua', 'hadith', 'quran'].contains(item.type))
                  Text(
                    item.displaySource(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: rText(context, 8, color: colors.muted),
                  ),
              ],
            ),
          ),
          if (!verse) ...[
            const SizedBox(width: 6),
            SizedBox(
              width: 94,
              height: 90,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, .6, 1],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(rAsset(item.image), fit: BoxFit.cover),
                ),
              ),
            ),
          ],
          ReligiousRoundButton(
            icon: canPlay ? Icons.play_arrow : Icons.chevron_left,
            label: context.tr(
              canPlay ? 'religious.listenItem' : 'religious.itemDetails',
              args: {'title': item.displayTitle(context)},
            ),
            size: verse ? 29 : 24,
            filled: canPlay,
            onTap: () => canPlay
                ? host.play(context, item)
                : host.openItem(item, shareSection: shareSection),
          ),
        ],
      ),
    );
  }
}

class _ReligiousPlayer extends StatelessWidget {
  const _ReligiousPlayer({required this.host, this.compact = false});
  final ReligiousHostState host;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final media = host.controller.media;
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        if (media.current == null && !media.loading && media.error == null) {
          return const SizedBox.shrink();
        }
        final duration = media.duration ?? Duration.zero;
        final maximum = duration.inMilliseconds.toDouble();
        return ReligiousCard(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          media.current?.localizedTitle(
                                context,
                                host.controller.quran.repository!,
                              ) ??
                              context.religiousLabel('جارٍ تحميل الصوت'),
                          style: rText(context, 12, weight: FontWeight.w800),
                        ),
                        Text(
                          media.current?.localizedReciter(context) ?? '',
                          style: rText(
                            context,
                            10,
                            color: ReligiousColors(context).muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ReligiousRoundButton(
                    icon: media.playing ? Icons.pause : Icons.play_arrow,
                    label: media.playing
                        ? context.religiousLabel('إيقاف مؤقت')
                        : context.religiousLabel('تشغيل'),
                    filled: true,
                    onTap: media.toggle,
                  ),
                ],
              ),
              Directionality(
                textDirection:
                    LocalizationScope.maybeOf(context)?.language.direction ??
                    TextDirection.rtl,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 4,
                    ),
                  ),
                  child: Slider(
                    value: media.position.inMilliseconds.toDouble().clamp(
                      0,
                      maximum > 0 ? maximum : 1,
                    ),
                    max: maximum > 0 ? maximum : 1,
                    onChanged: maximum > 0
                        ? (v) => media.seek(Duration(milliseconds: v.round()))
                        : null,
                    activeColor: rAccent(context),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_duration(media.position), style: rText(context, 10)),
                  Text(
                    maximum > 0 ? _duration(duration) : '—',
                    style: rText(context, 10),
                  ),
                ],
              ),
              if (!compact)
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    TextButton(
                      onPressed: () => media.setSpeed(
                        media.speed >= 2 ? 0.5 : media.speed + 0.25,
                      ),
                      child: Text('${media.speed}×'),
                    ),
                    ReligiousRoundButton(
                      icon: Icons.skip_next,
                      label: context.religiousLabel('التالي'),
                      onTap: () => media.skip(1),
                    ),
                    ReligiousRoundButton(
                      icon: Icons.skip_previous,
                      label: context.religiousLabel('السابق'),
                      onTap: () => media.skip(-1),
                    ),
                    ReligiousRoundButton(
                      icon: media.sleepTimerActive
                          ? Icons.timer
                          : Icons.timer_outlined,
                      label: context.religiousLabel('مؤقت النوم'),
                      onTap: () => chooseAudioTimer(context, media),
                    ),
                  ],
                ),
              if (media.error != null)
                Text(
                  media.error!,
                  style: rText(
                    context,
                    11,
                    color: ReligiousColors(context).text,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _duration(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';
