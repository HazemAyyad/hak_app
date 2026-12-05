import '../../../app_loading.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/device/haq_vibration.dart';
import '../../sharing/share_card.dart';
import '../../../app_appearance.dart';
import '../../../app_refresh.dart';
import '../../../navigation/more_page.dart';
import '../../account/presentation/account_hub.dart';
import '../../quran/presentation/quran_script.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import '../../religious_content/data/religious_controller.dart';
import '../../tasbih/data/tasbih_voice.dart';
import '../data/community_controller.dart';
import '../data/public_push.dart';
import 'community_media.dart';
import '../../../core/localization/ui_text.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/localization/locale_formats.dart';

part 'community_forms.dart';
part 'community_publications.dart';

const _communityHeaderHeight = 160.0;

String communityNumber(BuildContext context, num value) =>
    LocalizationScope.maybeOf(context)?.formats.number(value) ??
    value.toString();

String communityTitle(CommunitySection section) => switch (section) {
  CommunitySection.circles => 'حلقات الذكر',
  CommunitySection.prayers => 'ادعُ معي',
  CommunitySection.messages => 'رسائل حق',
  CommunitySection.stories => 'قصص حق',
};

class CommunityPage extends StatefulWidget {
  const CommunityPage({
    super.key,
    required this.religious,
    required this.section,
    this.controller,
    this.push,
    this.speech,
  });
  final ReligiousController religious;
  final CommunitySection section;
  final CommunityController? controller;
  final PublicPushController? push;
  final TasbihSpeech? speech;
  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  late final c =
      widget.controller ?? CommunityController(widget.religious.quran);
  late String owner;
  late String? credential;
  GlobalKey<NavigatorState> navigation = GlobalKey();
  @override
  void initState() {
    super.initState();
    owner = c.scope;
    credential = c.quran.account.token;
    c.addListener(_owner);
    unawaited(c.load(widget.section));
  }

  void _owner() {
    if (!mounted || owner == c.scope && credential == c.quran.account.token) {
      return;
    }
    setState(() {
      owner = c.scope;
      credential = c.quran.account.token;
      navigation = GlobalKey();
    });
    unawaited(c.load(widget.section));
  }

  @override
  void dispose() {
    c.removeListener(_owner);
    if (widget.controller == null) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final handled = await navigation.currentState?.maybePop() ?? false;
        if (!handled && context.mounted) Navigator.of(context).pop();
      },
      child: Navigator(
        key: navigation,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (nested) => _CommunityDirectory(
            c: c,
            religious: widget.religious,
            section: widget.section,
            onClose: () => Navigator.of(context).pop(),
            push: widget.push,
            speech: widget.speech,
          ),
        ),
      ),
    ),
  );
}

class _CommunityDirectory extends StatefulWidget {
  const _CommunityDirectory({
    required this.c,
    required this.religious,
    required this.section,
    required this.onClose,
    this.push,
    this.speech,
  });
  final CommunityController c;
  final ReligiousController religious;
  final CommunitySection section;
  final VoidCallback onClose;
  final PublicPushController? push;
  final TasbihSpeech? speech;
  @override
  State<_CommunityDirectory> createState() => _CommunityDirectoryState();
}

class _CommunityDirectoryState extends State<_CommunityDirectory>
    with WidgetsBindingObserver {
  CommunityController get c => widget.c;
  final _messageFeedScroll = ScrollController();
  Timer? _poll;
  bool _reading = false, _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_read);
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    final section = widget.section;
    if (section != CommunitySection.messages &&
        section != CommunitySection.circles) {
      return;
    }
    final interval = section == CommunitySection.circles
        ? const Duration(seconds: 10)
        : const Duration(minutes: 1);
    _poll = Timer.periodic(interval, (_) {
      if (!mounted || c.loading || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (section == CommunitySection.circles) {
        if (c.signedIn && c.items.length <= 20) {
          unawaited(c.load(section, quiet: true));
        }
      } else {
        unawaited(refresh());
      }
    });
  }

  void _read() {
    if (_reading ||
        !mounted ||
        !_foreground ||
        ModalRoute.of(context)?.isCurrent != true ||
        widget.section != CommunitySection.messages ||
        c.loading ||
        c.error != null ||
        c.items.isEmpty) {
      return;
    }
    final newest = c.items
        .map((e) => e['id'] as int)
        .reduce((a, b) => a > b ? a : b);
    if (newest <= c.readThrough) return;
    _reading = true;
    final owner = c.scope, token = c.quran.account.token;
    final earlier = c.readThrough;
    unawaited(() async {
      try {
        if (earlier > 0) await c.notifyNewMessage(newest);
        if (!mounted ||
            !_foreground ||
            c.scope != owner ||
            c.quran.account.token != token) {
          return;
        }
        await c.markRead();
      } catch (_) {
        if (mounted) setState(() => notice = 'تعذّر حفظ حالة قراءة الرسائل');
      } finally {
        _reading = false;
      }
    }());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Notification shade and system prompts temporarily take window focus.
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      if (widget.section == CommunitySection.messages) unawaited(refresh());
    } else {
      _poll?.cancel();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _messageFeedScroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_read);
    super.dispose();
  }

  bool mine = false, savedOnly = false;
  String? filter, notice;
  Future<void> refresh({bool more = false}) async {
    await c.load(
      widget.section,
      more: more,
      mine: mine,
      savedOnly: savedOnly,
      filter: filter,
    );
  }

  bool get private =>
      widget.section == CommunitySection.circles ||
      widget.section == CommunitySection.prayers;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final palette = AppPalette.of(context);
      final messages = widget.section == CommunitySection.messages;
      final entries = c.items
          .where(
            (e) => messages
                ? c.visible(e) && (!savedOnly || c.saved.contains(e['id']))
                : true,
          )
          .toList();
      return Scaffold(
        backgroundColor: palette.background,
        appBar: messages
            ? AppBar(
                backgroundColor: palette.background,
                foregroundColor: palette.heading,
                surfaceTintColor: palette.background,
                leading: BackButton(onPressed: widget.onClose),
                bottom: _messageKindRail(context),
                actions: [
                  IconButton(
                    tooltip: context.communityLabel('المحفوظة'),
                    isSelected: savedOnly,
                    icon: const Icon(Icons.bookmark_border),
                    selectedIcon: const Icon(Icons.bookmark),
                    onPressed: () {
                      setState(() => savedOnly = !savedOnly);
                      if (_messageFeedScroll.hasClients) {
                        _messageFeedScroll.jumpTo(0);
                      }
                      unawaited(refresh());
                    },
                  ),
                  IconButton(
                    tooltip: context.communityLabel('خيارات الرسائل'),
                    onPressed: () => _messageOptions(context, c),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
                title: Text(
                  context.communityLabel(communityTitle(widget.section)),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              )
            : null,
        body: SafeArea(
          child: AppRefreshRegion(
            onRefresh: refresh,
            child: ListView(
              controller: messages ? _messageFeedScroll : null,
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                if (!messages)
                  DirectoryHeader(
                    preferredHeight: switch (widget.section) {
                      CommunitySection.circles ||
                      CommunitySection.prayers => _communityHeaderHeight,
                      _ => null,
                    },
                    title: context.communityLabel(
                      communityTitle(widget.section),
                    ),
                    subtitle: switch (widget.section) {
                      CommunitySection.circles => context.communityLabel(
                        'نجتمع على ذكر الله',
                      ),
                      CommunitySection.prayers => context.communityLabel(
                        'دعوة طيبة من القلب',
                      ),
                      _ => context.communityLabel('محتوى موثق يقرّبك من الله'),
                    },
                    onBack: widget.onClose,
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (private && !c.signedIn)
                        _CommunityCard(
                          child: Column(
                            children: [
                              Icon(
                                Icons.lock_outline,
                                color: palette.gold,
                                size: 42,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                context.communityLabel('سجّل الدخول للمتابعة'),
                                style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.communityLabel(
                                  'الحلقات والمشاركة تحتاج حساب حق. يمكنك متابعة بقية الأقسام كضيف.',
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(
                                      context,
                                      rootNavigator: true,
                                    ).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => Scaffold(
                                          body: SafeArea(
                                            child: AccountHubPage(
                                              controller: widget.religious,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                child: Text(
                                  context.communityLabel(
                                    'تسجيل الدخول أو إنشاء حساب',
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: widget.onClose,
                                child: Text(
                                  context.communityLabel('المتابعة كضيف'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (!private || c.signedIn) ...[
                        if (messages && widget.push != null)
                          _CommunityCard(
                            child: ListenableBuilder(
                              listenable: widget.push!,
                              builder: (context, _) {
                                final push = widget.push!;
                                return Column(
                                  children: [
                                    SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        context.communityLabel(
                                          'إشعارات الرسائل والتطبيق مغلق',
                                        ),
                                      ),
                                      subtitle: Text(
                                        !push.available
                                            ? context.tr(
                                                'community.push.unavailable',
                                                fallback:
                                                    'الإشعارات غير متاحة في هذا الإصدار.',
                                              )
                                            : push.busy
                                            ? context.tr(
                                                'community.push.updating',
                                                fallback:
                                                    'جارٍ تحديث إعداد الإشعارات…',
                                              )
                                            : context.tr(
                                                'community.push.description',
                                                fallback:
                                                    'تنبيه عند وصول رسالة جديدة، حتى والتطبيق مغلق.',
                                              ),
                                      ),
                                      value: push.wanted,
                                      onChanged: !push.available
                                          ? null
                                          : (value) => push.setEnabled(value),
                                    ),
                                    if (push.error case final error?)
                                      Text(switch (error) {
                                        'الإشعارات غير متاحة في هذا الإصدار.' =>
                                          context.tr(
                                            'community.push.unavailable',
                                            fallback: error,
                                          ),
                                        'تعذّر تفعيل الإشعارات. تحقق من اتصال الإنترنت وأعد المحاولة.' =>
                                          context.tr(
                                            'community.push.enableFailed',
                                            fallback: error,
                                          ),
                                        _ => context.communityLabel(error),
                                      }, textAlign: TextAlign.center),
                                    if (push.available && push.error != null)
                                      TextButton(
                                        onPressed: push.busy
                                            ? null
                                            : () =>
                                                  push.setEnabled(push.wanted),
                                        child: Text(
                                          context.communityLabel(
                                            'إعادة المحاولة',
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        if (widget.section == CommunitySection.prayers)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text(context.communityLabel('ادع معي')),
                                selected: !mine,
                                onSelected: (_) {
                                  setState(() => mine = false);
                                  refresh();
                                },
                              ),
                              ChoiceChip(
                                label: Text(context.communityLabel('أدعيتي')),
                                selected: mine,
                                onSelected: (_) {
                                  setState(() => mine = true);
                                  refresh();
                                },
                              ),
                              ActionChip(
                                label: Text(
                                  context.communityLabel('الحسابات المحظورة'),
                                ),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => _BlockedAccounts(c: c),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (c.enabled == false)
                          _CommunityCard(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.cloud_off_outlined,
                                  color: palette.gold,
                                  size: 40,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  context.communityLabel(
                                    'خدمات المجتمع غير متاحة حاليًا',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  context.communityLabel(
                                    'لا توجد أعداد أو منشورات تجريبية. أعد المحاولة عند تفعيل الخدمة.',
                                  ),
                                ),
                                TextButton(
                                  onPressed: refresh,
                                  child: Text(
                                    context.communityLabel('إعادة المحاولة'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (c.loading)
                          const Padding(
                            padding: EdgeInsets.all(18),
                            child: AppLoadingSkeleton(page: false),
                          ),
                        if (c.error != null)
                          _CommunityNotice(c.error!, onRetry: refresh),
                        if (c.localError != null)
                          _CommunityNotice(c.localError!),
                        if (c.enabled == true &&
                            !c.loading &&
                            c.error == null &&
                            entries.isEmpty)
                          _CommunityCard(
                            child: Column(
                              children: [
                                if (messages) ...[
                                  Icon(
                                    savedOnly
                                        ? Icons.bookmark_border
                                        : Icons.inbox_outlined,
                                    color: palette.tealHeading,
                                    size: 32,
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Text(switch (widget.section) {
                                  CommunitySection.circles =>
                                    context.communityLabel(
                                      'لا حلقات منشورة حاليًا',
                                    ),
                                  CommunitySection.prayers =>
                                    mine
                                        ? context.communityLabel(
                                            'لم تشارك دعاءً بعد',
                                          )
                                        : context.communityLabel(
                                            'لا مشاركات معتمدة حاليًا',
                                          ),
                                  _ =>
                                    savedOnly
                                        ? context.communityLabel(
                                            'لا رسائل محفوظة ضمن النتائج',
                                          )
                                        : context.communityLabel(
                                            'لا محتوى منشور حاليًا',
                                          ),
                                }, textAlign: TextAlign.center),
                              ],
                            ),
                          ),
                        for (final row in entries)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: widget.section == CommunitySection.circles
                                  ? 10
                                  : 14,
                            ),
                            child: switch (widget.section) {
                              CommunitySection.circles => _CircleCard(
                                row: row,
                                onTap: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => _CircleReader(
                                        c: c,
                                        religious: widget.religious,
                                        speech: widget.speech,
                                        id: row['id'] as int,
                                        initial: row,
                                      ),
                                    ),
                                  );
                                  if (mounted) await refresh();
                                },
                              ),
                              CommunitySection.prayers => _PrayerCard(
                                c: c,
                                row: row,
                                onChanged: refresh,
                              ),
                              _ => _PublicationCard(
                                c: c,
                                row: row,
                                story:
                                    widget.section == CommunitySection.stories,
                                onOpen: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => CommunityStoryPage(
                                      c: c,
                                      rows: entries,
                                      index: entries.indexOf(row),
                                      beforeMedia: () async {
                                        await widget.religious.media.stop();
                                        await widget.religious.quran.audio
                                            .stop();
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            },
                          ),
                        if (c.next != null)
                          OutlinedButton(
                            onPressed: c.loading
                                ? null
                                : () => refresh(more: true),
                            child: Text(context.communityLabel('تحميل المزيد')),
                          ),
                        if (widget.section == CommunitySection.prayers &&
                            c.enabled == true)
                          FilledButton.icon(
                            onPressed: c.working
                                ? null
                                : () => _compose(context, c, onSent: refresh),
                            icon: const Icon(Icons.add),
                            label: Text(context.communityLabel('مشاركة دعاء')),
                          ),
                        if (notice != null) _CommunityNotice(notice!),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  PreferredSizeWidget _messageKindRail(BuildContext context) {
    final palette = AppPalette.of(context);
    final labelSize = MediaQuery.textScalerOf(context).scale(14);
    final height = 40 + labelSize * 1.5;
    return PreferredSize(
      preferredSize: Size.fromHeight(height),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: SingleChildScrollView(
          key: const ValueKey('message-kind-rail'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 6),
          child: Row(
            children: [
              for (final kind in publicationKinds.entries)
                Builder(
                  builder: (chipContext) {
                    final selected = filter == kind.key;
                    final accent = _messageFilterColor(palette, kind.key);
                    final foreground = selected ? accent : palette.heading;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        avatar: kind.key == null
                            ? null
                            : Icon(
                                _publicationIcon(kind.key),
                                size: 18,
                                color: foreground,
                              ),
                        label: Text(
                          kind.key == null
                              ? chipContext.religiousLabel(kind.value)
                              : chipContext.communityLabel(kind.value),
                        ),
                        labelStyle: TextStyle(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        side: selected
                            ? BorderSide.none
                            : BorderSide(color: palette.border),
                        backgroundColor: palette.surface,
                        selectedColor: accent.withValues(
                          alpha: palette.dark ? .22 : .13,
                        ),
                        selected: selected,
                        onSelected: (value) {
                          if (!value) return;
                          setState(() => filter = kind.key);
                          if (_messageFeedScroll.hasClients) {
                            _messageFeedScroll.jumpTo(0);
                          }
                          unawaited(
                            Scrollable.ensureVisible(
                              chipContext,
                              alignment: .5,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                            ),
                          );
                          unawaited(refresh());
                        },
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

  Color _messageFilterColor(AppPalette palette, String? kind) => switch (kind) {
    'hadith' =>
      palette.dark ? const Color(0xFFEBC47E) : const Color(0xFF8A510A),
    'dua' => palette.dark ? const Color(0xFFFFB991) : const Color(0xFF984623),
    'dhikr' || 'tasbih' =>
      palette.dark ? const Color(0xFFC9BFFF) : const Color(0xFF5D4AB1),
    'video' => palette.dark ? const Color(0xFFFFADAE) : const Color(0xFFA62D36),
    'link' => palette.dark ? const Color(0xFFA6D4FF) : const Color(0xFF1E5A94),
    _ => palette.tealHeading,
  };
}

class _CommunityCard extends StatelessWidget {
  const _CommunityCard({
    required this.child,
    this.onTap,
    this.borderColor,
    this.background,
    this.padding = const EdgeInsets.all(18),
  });
  final Widget child;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? background;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Material(
      color: background ?? p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: borderColor ?? p.border,
          width: borderColor == null ? 1 : 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: p.heading, height: 1.7),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _CommunityNotice extends StatelessWidget {
  const _CommunityNotice(this.text, {this.onRetry});
  final String text;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      children: [
        Text(
          context.communityLabel(text),
          textAlign: TextAlign.center,
          style: TextStyle(color: AppPalette.of(context).heading, height: 1.7),
        ),
        if (onRetry != null)
          TextButton(
            onPressed: onRetry,
            child: Text(context.communityLabel('إعادة المحاولة')),
          ),
      ],
    ),
  );
}

class _CircleCard extends StatelessWidget {
  const _CircleCard({required this.row, required this.onTap});
  final Map<String, dynamic> row;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final progress = circleProgress(row);
    final percent = ((row['total'] as int) * 100 ~/ (row['goal'] as int)).clamp(
      0,
      100,
    );
    final online = row['online'];
    return _CommunityCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: p.paleTeal,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.eco_outlined, color: p.tealHeading, size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['title'] as String,
                  textDirection: contentTextDirection(row['title'] as String),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                if (online is int)
                  Text(
                    context.tr(
                      'community.online',
                      args: {'count': communityNumber(context, online)},
                    ),
                    style: TextStyle(color: p.muted, fontSize: 12, height: 1.4),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      context.tr(
                        'community.circleCountProgress',
                        args: {
                          'total': communityNumber(
                            context,
                            row['total'] as num,
                          ),
                          'goal': communityNumber(context, row['goal'] as num),
                        },
                      ),
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    Text(
                      LocalizationScope.maybeOf(
                            context,
                          )?.formats.percent(percent / 100) ??
                          '$percent%',
                      style: TextStyle(
                        color: p.tealHeading,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: progress,
                  color: p.tealHeading,
                  minHeight: 4,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Icon(Icons.chevron_left, color: p.muted),
        ],
      ),
    );
  }
}

class _CircleActivityNumber extends StatefulWidget {
  const _CircleActivityNumber({
    super.key,
    required this.value,
    required this.text,
    required this.style,
  });
  final int value;
  final String text;
  final TextStyle style;
  @override
  State<_CircleActivityNumber> createState() => _CircleActivityNumberState();
}

class _CircleActivityNumberState extends State<_CircleActivityNumber>
    with SingleTickerProviderStateMixin {
  late final _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: 1,
  );
  @override
  void didUpdateWidget(covariant _CircleActivityNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _flash,
    builder: (context, _) => Text(
      widget.text,
      style: widget.style.copyWith(
        color: Color.lerp(
          const Color(0xFFB07B26),
          widget.style.color,
          _flash.value,
        ),
      ),
    ),
  );
}

class _CircleReader extends StatefulWidget {
  const _CircleReader({
    required this.c,
    required this.religious,
    required this.speech,
    required this.id,
    required this.initial,
  });
  final CommunityController c;
  final ReligiousController religious;
  final TasbihSpeech? speech;
  final int id;
  final Map<String, dynamic> initial;
  @override
  State<_CircleReader> createState() => _CircleReaderState();
}

class _CircleReaderState extends State<_CircleReader>
    with WidgetsBindingObserver {
  late Map<String, dynamic> row = widget.initial;
  late final _voice = TasbihVoice(widget.speech ?? DeviceTasbihSpeech.shared);
  late final String _owner;
  late final String? _credential;
  String? error;
  bool refreshing = false;
  bool _entering = false;
  bool _preparingVoice = false, _foreground = true;
  Map<String, dynamic>? _lastReceipt;
  Timer? _presenceTimer;
  Timer? _circleUpdates;
  Timer? _voiceFeedbackTimer;
  bool? _voiceFeedback;
  bool _pollingCircle = false;
  final _presenceSession = operationId();
  Future<void> _presenceLane = Future.value();
  CommunityController get c => widget.c;
  bool get _sameAccount =>
      c.scope == _owner && c.quran.account.token == _credential && c.signedIn;
  bool get _listening =>
      _preparingVoice || _voice.requested || _voice.starting || _voice.active;
  int get _mine => c.projectedMine(widget.id, row['mine'] as int);
  int get _total => (row['total'] as int) + _mine - (row['mine'] as int);
  int get _remaining => (row['goal'] as int) - _total;

  String? get _voicePhrase {
    final configured = row['voice_phrase'];
    final content = row['content'] as Map;
    final phrase =
        (configured is String ? configured : content['text'] as String).trim();
    return phrase.length <= 180 && normalizeTasbihSpeech(phrase).isNotEmpty
        ? phrase
        : null;
  }

  @override
  void initState() {
    super.initState();
    _owner = c.scope;
    _credential = c.quran.account.token;
    final latest = c.countReceipts[widget.id];
    if (latest != null && (latest['mine'] as int) >= (row['mine'] as int)) {
      _lastReceipt = latest;
      row = latest;
    }
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_countsChanged);
    _startPresence();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_enter());
      c.retryCounts(widget.id);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _startPresence();
    } else {
      _presenceTimer?.cancel();
      _circleUpdates?.cancel();
      unawaited(_presence(false));
    }
    if (!_foreground) {
      unawaited(_voice.stop());
    }
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    _circleUpdates?.cancel();
    _voiceFeedbackTimer?.cancel();
    unawaited(_presence(false));
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_countsChanged);
    _voice.dispose();
    super.dispose();
  }

  void _countsChanged() {
    final next = c.countReceipts[widget.id];
    if (mounted &&
        _sameAccount &&
        next != null &&
        !identical(next, _lastReceipt)) {
      _lastReceipt = next;
      setState(() => row = next);
    }
  }

  void _startPresence() {
    _presenceTimer?.cancel();
    _circleUpdates?.cancel();
    unawaited(_presence(true));
    _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (_foreground && ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_presence(true));
      }
    });
    _circleUpdates = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_foreground && ModalRoute.of(context)?.isCurrent == true) {
        unawaited(refresh(quiet: true));
      }
    });
  }

  Future<void> _presence(bool active) {
    _presenceLane = _presenceLane.then((_) async {
      if (!_sameAccount || (active && (!mounted || !_foreground))) return;
      try {
        final result = await c.request(
          'PUT',
          '/circles/${widget.id}/presence',
          data: {'session_id': _presenceSession, 'active': active},
        );
        if (active && mounted && _sameAccount && result['online'] is int) {
          setState(() => row = {...row, 'online': result['online']});
        }
      } catch (_) {
        // Older services omit presence. Confirmed contributions remain usable.
      }
    });
    return _presenceLane;
  }

  Future<void> _toggleVoice() async {
    if (_voice.requested || _voice.active || _voice.starting) {
      _voiceFeedbackTimer?.cancel();
      setState(() => _voiceFeedback = null);
      await _voice.stop();
      return;
    }
    if (_preparingVoice || !_foreground || !_sameAccount || _remaining <= 0) {
      return;
    }
    final phrase = _voicePhrase;
    if (phrase == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tasbihLabel('التعرف الصوتي غير متاح؛ العدّ اليدوي متاح'),
          ),
        ),
      );
      return;
    }

    setState(() => _preparingVoice = true);
    try {
      final audio = widget.religious.quran.audio;
      if (audio.playing) await audio.toggle();
      final media = widget.religious.media;
      if (media.playing) await media.toggle();
      if (!mounted ||
          !_foreground ||
          !_sameAccount ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      await _voice.startBatch(
        phrase,
        (amount) async {
          if (await _submitCount(amount) && mounted && _listening) {
            _showVoiceFeedback(true);
            unawaited(HaqVibration.medium());
          }
        },
        continuous: true,
        onMismatch: () => _showVoiceFeedback(false),
        onSilence: () {
          if (!mounted || !_foreground || !_sameAccount) return;
          unawaited(_voice.playIdleReminder());
        },
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tasbihLabel('التعرف الصوتي غير متاح؛ العدّ اليدوي متاح'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _preparingVoice = false);
    }
  }

  void _showVoiceFeedback(bool accepted) {
    if (!mounted || !_foreground || !_sameAccount || !_listening) return;
    _voiceFeedbackTimer?.cancel();
    setState(() => _voiceFeedback = accepted);
    _voiceFeedbackTimer = Timer(const Duration(milliseconds: 950), () {
      if (mounted) setState(() => _voiceFeedback = null);
    });
  }

  Future<bool> _submitCount(int amount) async {
    if (!mounted ||
        !_foreground ||
        ModalRoute.of(context)?.isCurrent != true ||
        !_sameAccount ||
        _remaining <= 0) {
      return false;
    }
    try {
      await c.enqueueCount(
        widget.id,
        amount: amount.clamp(1, _remaining),
        mine: row['mine'] as int,
      );
      return true;
    } catch (e) {
      if (mounted && _sameAccount) setState(() => error = c.message(e));
      return false;
    }
  }

  Future<void> _enter() async {
    if (!mounted || !_sameAccount || _entering || row['joined'] == true) return;
    setState(() => _entering = true);
    try {
      final next = await c.request(
        'PUT',
        '/circles/${widget.id}/membership',
        data: {'joined': true},
      );
      if (mounted && _sameAccount) {
        setState(() {
          row = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && _sameAccount) setState(() => error = c.message(e));
    } finally {
      if (mounted) setState(() => _entering = false);
    }
  }

  Future<void> refresh({bool quiet = false}) async {
    if (refreshing || _pollingCircle || !_sameAccount || !_foreground) return;
    final receiptBefore = _lastReceipt;
    if (quiet) {
      _pollingCircle = true;
    } else {
      setState(() => refreshing = true);
    }
    try {
      final next = await c.request('GET', '/circles/${widget.id}');
      if (mounted && _sameAccount && _foreground) {
        setState(() {
          // A poll begun before a count receipt must not roll that receipt back.
          row =
              !identical(receiptBefore, _lastReceipt) &&
                  (next['mine'] as int) < (row['mine'] as int)
              ? {...next, 'mine': row['mine'], 'total': row['total']}
              : next;
          error = null;
        });
        await _enter();
      }
    } catch (e) {
      if (mounted && !quiet && _sameAccount) {
        setState(() => error = c.message(e));
      }
    } finally {
      _pollingCircle = false;
      if (mounted && !quiet) setState(() => refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, _voice]),
    builder: (context, _) {
      final p = AppPalette.of(context);
      final content = row['content'] as Map;
      final total = _total;
      final goal = row['goal'] as int;
      final title = row['title'] as String;
      final voicePhrase = _voicePhrase;
      final feedback = _voiceFeedback;
      final feedbackColor = switch (feedback) {
        true => const Color(0xFF166534),
        false => const Color(0xFFB42318),
        null => null,
      };
      final countAvailable = _sameAccount && !refreshing && _remaining > 0;
      String countLabel(String key, num value) =>
          context.tr(key, args: {'count': communityNumber(context, value)});

      return Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.background,
          foregroundColor: p.heading,
          surfaceTintColor: p.background,
          toolbarHeight: 16 + MediaQuery.textScalerOf(context).scale(20) * 2,
          leading: const BackButton(),
          title: Text(
            title,
            textDirection: contentTextDirection(title),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: context.communityLabel('تحديث الأعداد من الخادم'),
              onPressed: c.working || refreshing || _listening ? null : refresh,
              icon: refreshing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: [
              _CommunityCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CircleActivityNumber(
                      key: const ValueKey('circle-total-number'),
                      value: total,
                      text: countLabel('community.total', total),
                      style: TextStyle(
                        color: p.tealHeading,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (total / goal).clamp(0, 1).toDouble(),
                      color: p.tealHeading,
                      backgroundColor: p.paleTeal,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      countLabel('community.goal', goal),
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _CircleActivityNumber(
                          key: const ValueKey('circle-online-number'),
                          value: (row['online'] ?? row['participants']) as int,
                          text: countLabel(
                            row['online'] is int
                                ? 'community.online'
                                : 'community.participants',
                            (row['online'] ?? row['participants']) as num,
                          ),
                          style: TextStyle(color: p.heading),
                        ),
                        _CircleActivityNumber(
                          key: const ValueKey('circle-mine-number'),
                          value: _mine,
                          text: countLabel('community.mine', _mine),
                          style: TextStyle(
                            color: p.tealHeading,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                key: const ValueKey('circle-touch-pad'),
                constraints: BoxConstraints(
                  minHeight: (MediaQuery.sizeOf(context).width - 32).clamp(
                    280,
                    500,
                  ),
                ),
                child: _CommunityCard(
                  borderColor: feedbackColor ?? p.tealHeading,
                  background: feedbackColor,
                  onTap: countAvailable ? () => _submitCount(1) : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        content['text'] as String,
                        textAlign: TextAlign.center,
                        textDirection: contentTextDirection(
                          content['text'] as String,
                        ),
                        style: TextStyle(
                          color: feedbackColor == null
                              ? p.heading
                              : Colors.white,
                          fontSize: 24,
                          height: 1.85,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        content['source'] as String,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: feedbackColor == null ? p.muted : Colors.white,
                        ),
                      ),
                      if (countAvailable) ...[
                        const SizedBox(height: 16),
                        Text(
                          feedback == null
                              ? context.tasbihLabel('اضغط للذكر')
                              : context.tr(
                                  feedback
                                      ? 'community.voiceCounted'
                                      : 'community.voiceMismatch',
                                ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: feedbackColor == null
                                ? p.tealHeading
                                : Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_listening || _voice.message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      children: [
                        Text(
                          context.tasbihLabel(
                            (_voice.active || _voice.requested)
                                ? 'العدّ بالصوت'
                                : _listening
                                ? 'جارٍ تجهيز الميكروفون…'
                                : _voice.message!,
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.muted, fontSize: 13),
                        ),
                        if ((_voice.active || _voice.requested) &&
                            voicePhrase != null)
                          Text(
                            voicePhrase,
                            textAlign: TextAlign.center,
                            textDirection: contentTextDirection(voicePhrase),
                            style: TextStyle(
                              color: p.tealHeading,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (c.countErrors[widget.id] != null)
                _CommunityNotice(
                  c.countErrors[widget.id]!,
                  onRetry: () => c.retryCounts(widget.id, delay: Duration.zero),
                ),
              if (error != null) _CommunityNotice(error!),
            ],
          ),
        ),
        bottomNavigationBar: Material(
          color: p.surface,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    onPressed: countAvailable ? () => _submitCount(1) : null,
                    icon: const Icon(Icons.add),
                    label: Text(
                      context.communityLabel('مساهمة واحدة'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Tooltip(
                      message: context.tasbihLabel(
                        _listening ? 'إيقاف الاستماع' : 'العدّ بالصوت',
                      ),
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        ),
                        onPressed:
                            _voice.requested ||
                                _voice.active ||
                                _voice.starting ||
                                countAvailable
                            ? _toggleVoice
                            : null,
                        icon: Icon(
                          _listening ? Icons.mic_off_outlined : Icons.mic_none,
                        ),
                        label: Text(
                          context.tasbihLabel(
                            _listening ? 'إيقاف الاستماع' : 'العدّ بالصوت',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _PrayerCard extends StatelessWidget {
  const _PrayerCard({
    required this.c,
    required this.row,
    required this.onChanged,
  });
  final CommunityController c;
  final Map<String, dynamic> row;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _CommunityCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.person_outline, color: p.gold, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  row['author'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: context.communityLabel('خيارات المشاركة'),
                onSelected: (value) =>
                    _entryAction(context, c, row, value, onChanged),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'copy',
                    child: Text(context.communityLabel('نسخ')),
                  ),
                  PopupMenuItem(
                    value: 'share',
                    child: Text(context.communityLabel('مشاركة')),
                  ),
                  if (row['mine'] == true)
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(context.communityLabel('حذف مشاركتي')),
                    )
                  else ...[
                    PopupMenuItem(
                      value: 'report',
                      child: Text(context.communityLabel('شكاية منشور')),
                    ),
                    PopupMenuItem(
                      value: 'reportAccount',
                      child: Text(context.communityLabel('شكاية الحساب')),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      child: Text(context.communityLabel('حظر الحساب')),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (row['status'] != 'approved')
            Text(
              row['status'] == 'pending'
                  ? context.communityLabel('بانتظار المراجعة')
                  : context.communityLabel('غير معتمدة للنشر'),
              style: TextStyle(color: p.gold, fontSize: 12),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Text(
              row['body'] as String,
              textDirection: contentTextDirection(row['body'] as String),
              style: TextStyle(fontSize: 22, height: 1.9, color: p.tealHeading),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: c.working || row['status'] != 'approved'
                    ? null
                    : () async {
                        await c.mutate(
                          'PUT',
                          '/entries/${row['id']}/like',
                          data: {'liked': row['liked'] != true},
                        );
                        await onChanged();
                      },
                icon: Icon(
                  row['liked'] == true ? Icons.favorite : Icons.favorite_border,
                ),
                label: Text(communityNumber(context, row['likes'] as num)),
              ),
              TextButton.icon(
                onPressed: row['status'] != 'approved'
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _CommentsPage(c: c, parent: row),
                        ),
                      ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(communityNumber(context, row['comments'] as num)),
              ),
              IconButton(
                onPressed: () => chooseContentShare(
                  context,
                  ShareCardContent.message(
                    row['body'] as String,
                    heading: context.tr(
                      'sharing.prayers',
                      fallback: 'من ادعُ معي',
                    ),
                  ),
                ),
                tooltip: context.communityLabel('مشاركة'),
                icon: const Icon(Icons.share_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
