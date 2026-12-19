part of 'main.dart';

const _homeTeal = Color(0xFF00818B);
const _homeGold = Color(0xFFCAA15D);

String _homePlural(BuildContext context, String key, int count) =>
    LocalizationScope.maybeOf(context)?.pluralText('home.$key', count) ??
    (key == 'pages' ? '$count صفحة' : '$count قراءة اليوم');

String _homeHijri(BuildContext context, PrayerController? controller) {
  if (controller != null) return prayerHijriInterfaceLabel(context, controller);
  final localization = LocalizationScope.maybeOf(context);
  final now = DateTime.now();
  if (localization == null || localization.code == 'ar') {
    return prayerHijriDate(now);
  }
  final parts = prayerHijriParts(now);
  if (parts == null) return prayerHijriDate(now);
  return localization.text(
    'prayer.hijriDate',
    args: {
      'day': localization.formats.integer(parts.day),
      'month': localization.text('prayer.hijriMonth.${parts.month}'),
      'year': localization.formats.integer(parts.year),
    },
  );
}

TextStyle _homeText(
  BuildContext context,
  double size, {
  FontWeight weight = FontWeight.w600,
  Color? color,
}) => TextStyle(
  fontSize: size,
  height: 1.45,
  fontWeight: weight,
  color: color ?? AppPalette.of(context).heading,
);

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({
    required this.name,
    required this.accountPhotoUrl,
    required this.onAccount,
    required this.onLanguage,
    required this.onSearch,
    required this.onNotifications,
  });
  final String name;
  final String? accountPhotoUrl;
  final VoidCallback onAccount, onLanguage, onSearch, onNotifications;
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final dark = palette.dark;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(
          child: Transform.flip(
            // The artwork leaves room for the greeting on the right in Arabic.
            // Mirror only the scenery for LTR; the logo and controls stay intact.
            flipX: Directionality.of(context) == TextDirection.ltr,
            child: DecoratedBox(
              decoration: BoxDecoration(
                image: DecorationImage(
                  image: AssetImage(
                    'assets/home/header_${dark ? 'dark' : 'light'}.webp',
                  ),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  colorFilter: palette.black
                      ? const ColorFilter.mode(
                          Colors.grey,
                          BlendMode.saturation,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
        Container(
          height:
              198 + top + (MediaQuery.textScalerOf(context).scale(1) - 1) * 80,
          padding: EdgeInsets.fromLTRB(20, top + 14, 20, 12),
          child: Stack(
            children: [
              Row(
                children: [
                  _RoundButton(
                    icon: Icons.person_outline,
                    imageUrl: accountPhotoUrl,
                    onTap: onAccount,
                    tooltip: context.homeLabel('الحساب'),
                  ),
                  const SizedBox(width: 10),
                  _RoundButton(
                    icon: Icons.language,
                    onTap: onLanguage,
                    tooltip: context.tr(
                      'language.title',
                      fallback: 'لغة التطبيق',
                    ),
                  ),
                  const Spacer(),
                  _RoundButton(
                    icon: Icons.search,
                    onTap: onSearch,
                    tooltip: context.homeLabel('البحث في حق'),
                  ),
                  const SizedBox(width: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _RoundButton(
                        icon: Icons.notifications_none,
                        onTap: onNotifications,
                        tooltip: context.homeLabel('رسائل حق'),
                      ),
                    ],
                  ),
                ],
              ),
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SizedBox.square(
                    dimension: math.min(
                      82,
                      MediaQuery.sizeOf(context).width - 244,
                    ),
                    child: Image.asset(
                      haqLogoAsset(darkBackground: dark),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.bottomStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: Directionality.of(context) == TextDirection.ltr
                        ? (MediaQuery.sizeOf(context).width - 44) * .68
                        : double.infinity,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.homeLabel('مرحبًا بك'),
                        style: _homeText(context, 12),
                      ),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _homeText(context, 19, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.homeLabel(
                          'تقبّل الله طاعاتك.. وجعلنا وإياك من أهل القرآن',
                        ),
                        style: _homeText(context, 10, weight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.imageUrl,
  });
  final String? tooltip;
  final String? imageUrl;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final fallback = Icon(
      icon,
      size: 25,
      color: appAccent(context, palette.heading),
    );
    final url = imageUrl;
    return Material(
      color: palette.dark ? const Color(0xBB24414D) : const Color(0xEEFFFFFF),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        padding: EdgeInsets.zero,
        icon: url == null || url.isEmpty
            ? fallback
            : ClipOval(
                child: Image.network(
                  url,
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  frameBuilder: (_, image, frame, _) =>
                      frame == null ? fallback : image,
                  errorBuilder: (_, _, _) => fallback,
                ),
              ),
      ),
    );
  }
}

class PrayerCard extends StatelessWidget {
  const PrayerCard({
    super.key,
    this.controller,
    this.onTap,
    this.onPrayerTap,
    this.onQiblaTap,
    this.active = true,
  });
  final VoidCallback? onQiblaTap;
  final bool active;
  final ValueChanged<PrayerName>? onPrayerTap;
  final PrayerController? controller;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller ?? const AlwaysStoppedAnimation(0),
    builder: (context, _) => _content(context),
  );
  Widget _content(BuildContext context) {
    final palette = AppPalette.of(context);
    String time(PrayerName name) {
      final moment = controller?.today?.moments
          .where((m) => m.name == name)
          .firstOrNull;
      return moment == null
          ? '--:--'
          : quranFormats(context).clock12(moment.time);
    }

    final localNow = controller?.localNow ?? DateTime.now();
    final formats = LocalizationScope.maybeOf(context)?.formats;
    final weekday =
        formats?.weekday(localNow) ??
        const [
          'الاثنين',
          'الثلاثاء',
          'الأربعاء',
          'الخميس',
          'الجمعة',
          'السبت',
          'الأحد',
        ][localNow.weekday - 1];
    final gregorian =
        formats?.gregorianDate(localNow) ?? prayerGregorianDate(localNow);
    final prayers = [
      ('الفجر', time(PrayerName.fajr), PrayerName.fajr),
      ('الظهر', time(PrayerName.dhuhr), PrayerName.dhuhr),
      ('العصر', time(PrayerName.asr), PrayerName.asr),
      ('المغرب', time(PrayerName.maghrib), PrayerName.maghrib),
      ('العشاء', time(PrayerName.isha), PrayerName.isha),
    ];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: _Surface(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            HomePrayerCompass(
              controller: controller,
              active: active,
              onOpen: onQiblaTap ?? onTap ?? () {},
              expandedDetails: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 19,
                          color: appAccent(context, palette.heading),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            controller?.config.location?.label ??
                                context.homeLabel('الموقع غير محدد'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: _homeText(
                              context,
                              14,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          weekday,
                          key: const ValueKey('home-weekday'),
                          style: _homeText(
                            context,
                            16,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _homeHijri(context, controller),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _homeText(context, 13, color: palette.muted),
                        ),
                        Text(
                          gregorian,
                          key: const ValueKey('home-gregorian-date'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _homeText(context, 13, color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              details: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    LocalizationScope.maybeOf(context)?.formats.weekday(
                          controller?.localNow ?? DateTime.now(),
                        ) ??
                        const [
                          'الاثنين',
                          'الثلاثاء',
                          'الأربعاء',
                          'الخميس',
                          'الجمعة',
                          'السبت',
                          'الأحد',
                        ][(controller?.localNow ?? DateTime.now()).weekday - 1],
                    key: const ValueKey('home-weekday'),
                    style: _homeText(context, 10),
                  ),
                  Text(
                    _homeHijri(context, controller),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _homeText(context, 10, color: palette.muted),
                  ),
                  Text(
                    LocalizationScope.maybeOf(context)?.formats.gregorianDate(
                          controller?.localNow ?? DateTime.now(),
                        ) ??
                        prayerGregorianDate(
                          controller?.localNow ?? DateTime.now(),
                        ),
                    key: const ValueKey('home-gregorian-date'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _homeText(context, 10, color: palette.muted),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 13,
                        color: appAccent(context, palette.heading),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          controller?.config.location?.label ??
                              context.homeLabel('الموقع غير محدد'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _homeText(context, 10, color: palette.muted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: palette.dark
                    ? const Color(0xFF142F3B)
                    : const Color(0xFFF8F5ED),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                children: prayers.map((prayer) {
                  final selected =
                      prayer.$1 == controller?.upcoming?.name.label;
                  final color = selected ? Colors.white : palette.heading;
                  return Expanded(
                    child: InkWell(
                      key: ValueKey(
                        'home-prayer-${PrayerName.values.firstWhere((p) => p.label == prayer.$1).name}',
                      ),
                      onTap: onPrayerTap == null
                          ? onTap
                          : () => onPrayerTap!(
                              PrayerName.values.firstWhere(
                                (p) => p.label == prayer.$1,
                              ),
                            ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        decoration: selected
                            ? BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    appAccentFill(
                                      context,
                                      const Color(0xFF008C96),
                                    ),
                                    appAccentFill(
                                      context,
                                      const Color(0xFF00616C),
                                    ),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              )
                            : null,
                        child: Column(
                          children: [
                            HomePrayerIcon(
                              prayer: prayer.$3,
                              size: 20,
                              color:
                                  palette.accent != null &&
                                      !palette.accent!.original
                                  ? selected
                                        ? Colors.white
                                        : palette.tealHeading
                                  : prayer.$1 == 'العشاء'
                                  ? color
                                  : _homeGold,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.prayerLabel(prayer.$1),
                              style: _homeText(context, 10, color: color),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              prayer.$2,
                              textDirection: TextDirection.ltr,
                              style: _homeText(
                                context,
                                10.5,
                                weight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QuickServices extends StatelessWidget {
  const QuickServices({
    super.key,
    this.onQuranTap,
    this.onMoreTap,
    this.onHadithTap,
    this.onAdhkarTap,
    this.onKhatmaTap,
    this.onTasbihTap,
    this.onFeelingsTap,
    this.onSakinahTap,
  });
  final VoidCallback? onQuranTap,
      onMoreTap,
      onHadithTap,
      onAdhkarTap,
      onKhatmaTap,
      onTasbihTap,
      onFeelingsTap,
      onSakinahTap;
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    const items = [
      ('القرآن الكريم', Icons.auto_stories_outlined, 'book'),
      ('الأذكار اليومية', Icons.spa_outlined, 'dhikr'),
      ('الختمة', Icons.bookmark_added_outlined, 'khatma'),
      ('العداد والتسبيح', Icons.radio_button_checked, 'beads'),
      ('المزيد', Icons.grid_view_rounded, 'grid'),
      ('الأحاديث', Icons.menu_book_outlined, 'hadith'),
      ('ماذا تشعر؟', Icons.favorite, 'heart'),
      ('سكينة', Icons.air_outlined, 'sakinah'),
    ];
    final translated =
        (LocalizationScope.maybeOf(context)?.code ?? 'ar') != 'ar';
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) => GridView.builder(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: math.max(
            (constraints.maxWidth - 24) / 4 * .82 * scale,
            28 + 4 + (translated ? 26 : 16) * scale + 8,
          ),
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final warm = index == 5 || index == 6;
          final originalBackground = index == 0
              ? (palette.dark
                    ? const Color(0xFF073342)
                    : const Color(0xFF175366))
              : warm
              ? (palette.dark
                    ? const Color(0xFF303A3B)
                    : const Color(0xFFF7F1E4))
              : palette.dark
              ? (index == 2 || index == 7
                    ? const Color(0xFF142E3B)
                    : const Color(0xFF073C45))
              : const Color(0xFFE8F0EC);
          final originalColor = warm
              ? _homeGold
              : index == 0
              ? const Color(0xFFFFF5DD)
              : palette.dark
              ? const Color(0xFFA8D6DD)
              : const Color(0xFF075C69);
          final custom = palette.accent != null && !palette.accent!.original;
          final background = custom
              ? index == 0
                    ? palette.accent!.strong
                    : palette.paleTeal
              : originalBackground;
          final color = custom && index != 0
              ? palette.tealHeading
              : originalColor;
          return Material(
            color: background,
            borderRadius: BorderRadius.circular(15),
            child: InkWell(
              key: ValueKey('home-service-$index'),
              onTap: [
                onQuranTap,
                onAdhkarTap,
                onKhatmaTap,
                onTasbihTap,
                onMoreTap,
                onHadithTap,
                onFeelingsTap,
                onSakinahTap,
              ][index],
              borderRadius: BorderRadius.circular(15),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _HomeGlyph(
                    kind: items[index].$3,
                    fallback: items[index].$2,
                    color: color,
                    size: 28,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    index == 7
                        ? AppFeature.sakinah.localizedTitle(context)
                        : index == 5
                        ? context.tr(
                            'feature.short.hadith',
                            fallback: items[index].$1,
                          )
                        : context.homeLabel(items[index].$1),
                    maxLines: translated ? 2 : 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: _homeText(
                      context,
                      10,
                      color: index == 0 ? Colors.white : palette.heading,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class DhikrCard extends StatelessWidget {
  const DhikrCard({super.key, this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final day = AppearanceScope.of(context).isDaytime;
    final title = day
        ? context.homeLabel('أذكار الصباح')
        : context.homeLabel('أذكار المساء');
    final invitation = day
        ? context.homeLabel('ابدأ يومك بذكر الله')
        : context.homeLabel('اختم يومك بذكر الله');
    return _PhotoCard(
      image: day ? 'assets/home/dawn.webp' : 'assets/home/lantern.webp',
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      day
                          ? Icons.wb_sunny_outlined
                          : Icons.nights_stay_outlined,
                      color: appAccent(context, _homeGold),
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: _homeText(context, 16, weight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                Text(invitation, style: _homeText(context, 11)),
                const SizedBox(height: 5),
                Text(
                  day
                      ? context.homeLabel(
                          'مجموعة من الأذكار الصحيحة لبدء يومك بالبركة والطمأنينة.',
                        )
                      : context.homeLabel(
                          'مجموعة من الأذكار الصحيحة لمساء يملؤه الذكر والطمأنينة.',
                        ),
                  style: _homeText(context, 10, weight: FontWeight.w500),
                ),
                const Spacer(),
                _HomeButton(
                  label: context.homeLabel('عرض الأذكار'),
                  gold: true,
                  onPressed: onTap,
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomRight,
              child: _ShareButton(text: invitation, heading: title),
            ),
          ),
        ],
      ),
    );
  }
}

class ReadingCard extends StatelessWidget {
  const ReadingCard({super.key, this.controller, this.onContinue});
  final QuranController? controller;
  final VoidCallback? onContinue;
  @override
  Widget build(BuildContext context) => controller == null
      ? _card(context)
      : ListenableBuilder(
          listenable: controller!,
          builder: (context, _) => _card(context),
        );
  Widget _card(BuildContext context) {
    final verse = controller?.lastVerse;
    final surah = verse == null
        ? null
        : controller!.repository!.surah(verse.surah);
    return _PhotoCard(
      image: 'assets/home/reading.webp',
      height: 130,
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.homeLabel('أكمل من حيث توقفت'),
                  style: _homeText(context, 13, weight: FontWeight.w800),
                ),
                const Spacer(),
                Text(
                  surah == null
                      ? context.homeLabel('ابدأ رحلتك مع القرآن')
                      : surah.localizedTitle(context),
                  style: _homeText(context, 14, weight: FontWeight.w800),
                ),
                Text(
                  verse == null
                      ? context.homeLabel('سيُحفظ موضع قراءتك هنا')
                      : context.tr(
                          'home.ayah',
                          args: {'number': quranNumber(context, verse.ayah)},
                        ),
                  style: _homeText(
                    context,
                    11,
                    color: AppPalette.of(context).muted,
                  ),
                ),
                const SizedBox(height: 5),
                LinearProgressIndicator(
                  value: verse == null ? 0 : verse.ayah / surah!.ayahCount,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(6),
                  color: appAccent(context, _homeTeal),
                  backgroundColor: AppPalette.of(context).dark
                      ? const Color(0xFF29404A)
                      : const Color(0xFFE4E1DB),
                ),
                const SizedBox(height: 6),
                _HomeButton(
                  label: context.homeLabel('متابعة القراءة'),
                  onPressed: onContinue,
                  arrow: true,
                ),
              ],
            ),
          ),
          const Spacer(flex: 4),
        ],
      ),
    );
  }
}

class DailyVerseCard extends StatelessWidget {
  const DailyVerseCard({
    super.key,
    this.onTafsir,
    this.selectedVerse,
    this.surahName,
  });
  final QuranVerse? selectedVerse;
  final String? surahName;
  final VoidCallback? onTafsir;
  static const verse =
      'وَمَن يَتَّقِ اللَّهَ يَجْعَل لَّهُ مِنْ أَمْرِهِ يُسْرًا';
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return _Surface(
      padding: const EdgeInsets.all(9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.homeLabel('محتوى اليوم'),
                        style: _homeText(context, 13, weight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: palette.dark
                              ? const Color(0xFF06525A)
                              : const Color(0xFFF8EBCB),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          context.homeLabel('آية اليوم'),
                          style: _homeText(
                            context,
                            10,
                            color: palette.dark
                                ? Colors.white
                                : const Color(0xFFB18A43),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '${selectedVerse?.text ?? verse} ﴿${selectedVerse?.ayah.toString() ?? '4'}﴾',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 18,
                    height: 1.5,
                    color: palette.heading,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  selectedVerse == null || selectedVerse!.key == '65:4'
                      ? context.homeLabel('سورة الطلاق - الآية 4')
                      : '${surahName ?? ''} — ${selectedVerse!.ayah}',
                  style: _homeText(context, 10, color: palette.tealHeading),
                ),
                const SizedBox(height: 5),
                OutlinedButton(
                  onPressed:
                      onTafsir ??
                      () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(context.homeLabel('آية اليوم')),
                          content: Text(
                            context.homeLabel(
                              'سورة الطلاق — الآية 4\n\nالتفسير غير متاح حاليًا دون مصدر تفسير معتمد.',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(context.homeLabel('إغلاق')),
                            ),
                          ],
                        ),
                      ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.heading,
                    backgroundColor: palette.neutral,
                    side: BorderSide(color: palette.border),
                    minimumSize: const Size(120, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    context.homeLabel('عرض التفسير'),
                    style: _homeText(context, 10, weight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 80,
            height: 126,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/home/header_${palette.dark ? 'dark' : 'light'}.webp',
                  fit: BoxFit.cover,
                  alignment: const Alignment(-.65, 0),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _ShareButton(
                      text: selectedVerse?.text ?? verse,
                      heading: context.homeLabel('آية اليوم'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class JourneyCards extends StatelessWidget {
  const JourneyCards({super.key, this.controller, this.onFeature});
  final ReligiousController? controller;
  final ValueChanged<AppFeature>? onFeature;
  @override
  Widget build(BuildContext context) => ProgressSummary(
    controller: controller,
    builder: (context, c, failed) => _content(context, c, failed),
  );
  Widget _content(BuildContext context, ProgressController? c, bool failed) {
    final palette = AppPalette.of(context);
    final habits = c?.habits.where((h) => c.due(h)).toList() ?? [];
    final goal = habits.fold<int>(0, (sum, h) => sum + h.target);
    final done = habits.fold<int>(0, (sum, h) => sum + c!.habitCount(h));
    final totals = c?.totals(date: c.day);
    final active = c?.khatmas
        .where((k) => k.archived != true && !c.completed(k))
        .firstOrNull;
    final adhkarGoal =
        c?.sessions.values
            .where((s) => s.day == c.day)
            .fold<int>(
              0,
              (sum, s) => sum + s.targets.values.fold<int>(0, (a, b) => a + b),
            ) ??
        0;
    final unavailable = failed ? context.homeLabel('تعذّر التحميل') : '—';
    final items = [
      (
        context.homeLabel('العادات'),
        c == null
            ? unavailable
            : context.tr(
                'home.habitsToday',
                args: {
                  'done': quranNumber(context, done),
                  'goal': quranNumber(context, goal),
                },
              ),
        Icons.spa_outlined,
        'leaf',
        goal == 0 ? 0.0 : done / goal,
      ),
      (
        context.homeLabel('الأذكار'),
        c == null
            ? unavailable
            : _homePlural(context, 'readingsToday', totals!.adhkar),
        Icons.radio_button_checked,
        'beads',
        adhkarGoal == 0 ? 0.0 : (totals!.adhkar / adhkarGoal).clamp(0.0, 1.0),
      ),
      (
        context.homeLabel('الختمة'),
        c == null
            ? unavailable
            : active == null
            ? context.homeLabel('لم تبدأ بعد')
            : _homePlural(context, 'pages', c.readPages(active).length),
        Icons.menu_book_outlined,
        'khatma',
        active == null ? 0.0 : c!.fraction(active),
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => onFeature?.call(
                [AppFeature.habits, AppFeature.adhkar, AppFeature.khatma][i],
              ),
              child: _Surface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                child: Column(
                  children: [
                    _HomeGlyph(
                      kind: items[i].$4,
                      fallback: items[i].$3,
                      color: appAccent(
                        context,
                        palette.dark ? const Color(0xFF9ED9DF) : _homeTeal,
                      ),
                      size: 23,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      items[i].$1,
                      style: _homeText(context, 11, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: LinearProgressIndicator(
                        value: items[i].$5,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(8),
                        color: appAccent(context, _homeTeal),
                        backgroundColor: palette.dark
                            ? const Color(0xFF263F4C)
                            : const Color(0xFFEAE7E1),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      items[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _homeText(context, 10, color: palette.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class FridayCard extends StatelessWidget {
  const FridayCard({super.key, this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => _PhotoCard(
    image:
        'assets/home/header_${AppPalette.of(context).dark ? 'dark' : 'light'}.webp',
    height: 118,
    minimumHeight: 118,
    imageAlignment: Alignment.bottomLeft,
    child: Row(
      children: [
        Expanded(
          flex: 7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.calendar_month,
                    size: 16,
                    color: appAccent(context, AppPalette.of(context).heading),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      context.homeLabel('محتوى خاص'),
                      style: _homeText(context, 10),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                context.homeLabel('يوم الجمعة'),
                style: _homeText(context, 16, weight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                context.homeLabel('سورة الكهف . الصلاة على النبي ﷺ'),
                style: _homeText(context, 10),
              ),
              const Spacer(),
              _HomeButton(
                label: context.homeLabel('عرض المحتوى'),
                gold: true,
                onPressed: onTap ?? () {},
              ),
            ],
          ),
        ),
        const Spacer(flex: 3),
      ],
    ),
  );
}

class ArticlesRow extends StatelessWidget {
  const ArticlesRow({super.key, required this.articles, required this.onOpen});
  final List<HomeArticle> articles;
  final ValueChanged<HomeArticle> onOpen;
  @override
  Widget build(BuildContext context) => articles.isEmpty
      ? _Surface(
          child: Text(context.homeLabel('لا توجد مقالات مطابقة حاليًا.')),
        )
      : Row(
          children: [
            for (var i = 0; i < math.min(2, articles.length); i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _ArticleCard(
                  article: articles[i],
                  onTap: () => onOpen(articles[i]),
                ),
              ),
            ],
          ],
        );
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.article, this.onTap});
  final VoidCallback? onTap;
  final HomeArticle article;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: article.title,
    child: GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Stack(
          children: [
            Positioned.fill(
              child: ArticleCover(article: article, height: double.infinity),
            ),
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withValues(alpha: .35)),
            ),
            Container(
              constraints: BoxConstraints(
                minHeight: 82 * MediaQuery.textScalerOf(context).scale(1),
              ),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppPalette.of(context).border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _homeGold,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      context.homeLabel(
                        article.kind == 'information' ? 'معلومة' : 'مقالة',
                      ),
                      style: _homeText(context, 10, color: Colors.white),
                    ),
                  ),
                  Text(
                    article.title,
                    textDirection: TextDirection.rtl,
                    style: _homeText(
                      context,
                      11,
                      color: Colors.white,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final dark = AppPalette.of(context).dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF102D3A) : const Color(0xFFFEFCF8),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: dark ? const Color(0xFF173A47) : const Color(0xFFF0EDE7),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: .05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: child,
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.child,
    required this.image,
    required this.height,
    this.minimumHeight = 0,
    this.imageAlignment = Alignment.center,
  });
  final Widget child;
  final String image;
  final double height, minimumHeight;
  final Alignment imageAlignment;
  @override
  Widget build(BuildContext context) {
    final dark = AppPalette.of(context).dark;
    return Container(
      constraints: BoxConstraints(
        minHeight: math.max(
          minimumHeight,
          height * MediaQuery.textScalerOf(context).scale(1),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark ? const Color(0xFF284652) : const Color(0xFFECE9E2),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: .06),
                  blurRadius: 8,
                ),
              ],
      ),
      child: IntrinsicHeight(
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: Image.asset(
                image,
                fit: BoxFit.cover,
                alignment: imageAlignment,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerEnd,
                    end: AlignmentDirectional.centerStart,
                    stops: const [0, .44, .68, 1],
                    colors: dark
                        ? const [
                            Color(0x00102D3A),
                            Color(0x20102D3A),
                            Color(0xED102D3A),
                            Color(0xFF102D3A),
                          ]
                        : const [
                            Color(0x00FFFCF7),
                            Color(0x99FFFCF7),
                            Color(0xF5FFFCF7),
                            Color(0xFFFFFCF7),
                          ],
                  ),
                ),
              ),
            ),
            Padding(padding: const EdgeInsets.all(10), child: child),
          ],
        ),
      ),
    );
  }
}

class _HomeButton extends StatelessWidget {
  const _HomeButton({
    required this.label,
    required this.onPressed,
    this.gold = false,
    this.arrow = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool gold, arrow;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: gold ? _homeGold : appAccentFill(context, _homeTeal),
        foregroundColor: gold && AppPalette.of(context).dark
            ? AppColors.navy
            : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(
                fontSize: 11,
                height: 1.1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (arrow) ...[
            const SizedBox(width: 10),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.chevron_left
                  : Icons.chevron_right,
              size: 18,
              textDirection: TextDirection.ltr,
            ),
          ],
        ],
      ),
    ),
  );
}

class _ShareButton extends StatelessWidget {
  const _ShareButton({required this.text, required this.heading});
  final String text, heading;
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xEEFFFFFF),
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: context.homeLabel('مشاركة'),
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      padding: EdgeInsets.zero,
      icon: Icon(
        Icons.share_outlined,
        size: 17,
        color: appAccentFill(context, AppColors.navy),
      ),
      onPressed: () => chooseContentShare(
        context,
        ShareCardContent.message(text, heading: heading),
      ),
    ),
  );
}

class _HomeGlyph extends StatelessWidget {
  const _HomeGlyph({
    required this.kind,
    required this.fallback,
    required this.color,
    required this.size,
  });
  final String kind;
  final IconData fallback;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => kind == 'khatma'
      ? KhatmaIcon(size: size, color: color)
      : kind == 'book' || kind == 'dhikr'
      ? FaithIcon(
          kind == 'book' ? FaithSymbol.quran : FaithSymbol.adhkar,
          size: size,
          color: color,
        )
      : kind == 'beads' || kind == 'kaaba'
      ? CustomPaint(
          size: Size.square(size),
          painter: _HomeGlyphPainter(kind, color),
        )
      : Icon(fallback, size: size, color: color);
}

class _HomeGlyphPainter extends CustomPainter {
  const _HomeGlyphPainter(this.kind, this.color);
  final String kind;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final paint = Paint()..color = color;
    if (kind == 'beads') {
      for (var i = 0; i < 19; i++) {
        final angle = i * 2 * math.pi / 20;
        canvas.drawCircle(
          Offset(14 + 9 * math.cos(angle), 14 + 11 * math.sin(angle)),
          1.9,
          paint,
        );
      }
      canvas.drawLine(
        const Offset(22, 21),
        const Offset(25, 27),
        paint..strokeWidth = 2,
      );
      canvas.drawOval(const Rect.fromLTWH(23, 26, 6, 5), paint);
    } else {
      final cube = Path()
        ..moveTo(3, 8)
        ..lineTo(16, 3)
        ..lineTo(29, 8)
        ..lineTo(29, 25)
        ..lineTo(16, 30)
        ..lineTo(3, 25)
        ..close();
      canvas.drawPath(cube, paint);
      final line = Paint()
        ..color = const Color(0xFFF8F0DC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawPath(
        Path()
          ..moveTo(3, 8)
          ..lineTo(16, 13)
          ..lineTo(29, 8)
          ..moveTo(16, 13)
          ..lineTo(16, 30),
        line,
      );
      canvas.drawPath(
        Path()
          ..moveTo(3, 12)
          ..lineTo(16, 17)
          ..lineTo(29, 12),
        line..strokeWidth = 3,
      );
      canvas.drawRect(
        const Rect.fromLTWH(21, 20, 3, 6),
        Paint()..color = const Color(0xFFF8F0DC),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HomeGlyphPainter oldDelegate) =>
      kind != oldDelegate.kind || color != oldDelegate.color;
}
