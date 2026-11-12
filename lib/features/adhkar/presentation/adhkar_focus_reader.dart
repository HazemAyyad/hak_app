part of 'adhkar_host.dart';

/// Observe short, stationary touches before the text selection gesture arena.
/// SelectionArea still owns long presses and selection handles. Short taps clear
/// its double-tap selection, so rapid counting never turns into text selection.
class _DhikrTapSelection extends StatefulWidget {
  const _DhikrTapSelection({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<_DhikrTapSelection> createState() => _DhikrTapSelectionState();
}

class _DhikrTapSelectionState extends State<_DhikrTapSelection> {
  final _selection = GlobalKey<SelectionAreaState>();
  int? _pointer;
  Offset? _origin;
  Duration? _started;
  Timer? _longPressTimer;
  bool _longTouch = false, _hasSelection = false;
  bool _moved = false, _heldSelection = false, _wasSelecting = false;

  void _clear() {
    if (!mounted) return;
    _selection.currentState?.selectableRegion.hideToolbar();
    _selection.currentState?.selectableRegion.clearSelection();
    _heldSelection = false;
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    onTap: widget.onTap,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (_pointer != null) {
          _moved = true;
          return;
        }
        _pointer = event.pointer;
        _origin = event.position;
        _started = event.timeStamp;
        _moved = false;
        _longTouch = false;
        _longPressTimer = Timer(kLongPressTimeout, () => _longTouch = true);
        _wasSelecting = _heldSelection;
      },
      onPointerMove: (event) {
        if (event.pointer == _pointer &&
            (event.position - _origin!).distance > kTouchSlop) {
          _moved = true;
        }
      },
      onPointerCancel: (event) {
        if (_pointer == event.pointer) {
          _pointer = null;
          _longPressTimer?.cancel();
        }
      },
      onPointerUp: (event) {
        if (_pointer != event.pointer) return;
        _longPressTimer?.cancel();
        final shortTap =
            !_moved &&
            !_longTouch &&
            event.timeStamp - _started! < kLongPressTimeout;
        _pointer = null;
        if (!shortTap) {
          if (!_moved) _heldSelection = _hasSelection;
          return;
        }
        final selecting = _wasSelecting;
        _clear();
        WidgetsBinding.instance.addPostFrameCallback((_) => _clear());
        WidgetsBinding.instance.ensureVisualUpdate();
        if (!selecting) widget.onTap?.call();
      },
      child: SelectionArea(
        key: _selection,
        onSelectionChanged: (selection) {
          _hasSelection = selection != null && selection.plainText.isNotEmpty;
          if (selection == null) _heldSelection = false;
        },
        child: widget.child,
      ),
    ),
  );
}

extension _AdhkarFocusReader on _AdhkarReaderState {
  Widget _readerToolbar(BuildContext context) {
    final colors = AppPalette.of(context);
    return Column(
      children: [
        Row(
          key: const ValueKey('adhkar-reader-toolbar'),
          textDirection: TextDirection.ltr,
          children: [
            IconButton(
              tooltip: context.adhkarLabel('العودة للأذكار'),
              onPressed: _leave,
              icon: const Icon(
                Icons.arrow_back,
                textDirection: TextDirection.ltr,
              ),
            ),
            Expanded(
              child: Text(
                c.group.displayTitle(context),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.heading,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('adhkar-reader-add'),
              tooltip: context.adhkarLabel('إضافة ذكر'),
              onPressed: c.available ? _addToGroup : null,
              icon: const Icon(Icons.add),
            ),
            IconButton(
              key: const ValueKey('adhkar-tools'),
              tooltip: context.tr('adhkar.settings'),
              onPressed: _settings,
              icon: const Icon(Icons.settings_outlined),
            ),
            PopupMenuButton<String>(
              key: const ValueKey('adhkar-reader-overflow'),
              tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
              enabled: c.available,
              onSelected: (action) {
                if (action == 'edit') {
                  unawaited(_editPersonalInGroup());
                } else if (action == 'reorder') {
                  unawaited(_options(action, c.current));
                } else {
                  unawaited(_readingActions());
                }
              },
              itemBuilder: (context) => [
                for (final (action, icon, label) in [
                  ('edit', Icons.edit_outlined, context.tr('adhkar.editMode')),
                  if (_editableGroup != null)
                    ('reorder', Icons.swap_vert, context.tr('adhkar.reorder')),
                  ('actions', Icons.tune, context.adhkarLabel('خيارات الذكر')),
                ])
                  PopupMenuItem(
                    value: action,
                    child: Row(
                      children: [
                        Icon(icon),
                        const SizedBox(width: 12),
                        Flexible(child: Text(label)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        LinearProgressIndicator(
          value: c.progress,
          minHeight: 3,
          color: colors.tealHeading,
          backgroundColor: colors.border,
        ),
      ],
    );
  }

  Widget _readingText(BuildContext context, DhikrEntry item) {
    final colors = AppPalette.of(context);
    final translated = item.presentation(context);
    final english = LocalizationScope.maybeOf(context)?.contentCode == 'en';
    final benefit = english && item.benefitEn.isNotEmpty
        ? item.benefitEn
        : item.benefit;
    final style = TextStyle(
      fontSize: c.settings.size,
      height: 1.85,
      color: colors.tealHeading,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.preface.isNotEmpty) ...[
          Text(
            item.preface,
            textDirection: adhkarTextDirection(item.preface),
            textAlign: TextAlign.center,
            style: style.copyWith(fontSize: 17),
          ),
          const SizedBox(height: 16),
        ],
        if (translated == null || item.hasScripture)
          Text(
            item.text,
            key: ValueKey('dhikr-full-text-${item.id}'),
            textDirection: item.contentDirection,
            textAlign: TextAlign.center,
            style: style.copyWith(fontFamily: c.settings.font),
          ),
        if (translated != null) ...[
          if (item.hasScripture) const SizedBox(height: 24),
          PresentedSourceText(
            translated,
            selectable: false,
            textAlign: TextAlign.center,
            style: style,
          ),
          if (translated.explanation.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              translated.explanation,
              textDirection: adhkarTextDirection(translated.explanation),
              style: style.copyWith(fontSize: 18),
            ),
          ],
        ],
        if (benefit.isNotEmpty) ...[
          const SizedBox(height: 28),
          Text(
            english ? 'Virtue and reward' : 'فضل الذكر وثوابه',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.gold, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            benefit,
            key: ValueKey('dhikr-benefit-${item.id}'),
            textDirection: adhkarTextDirection(benefit),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 16, height: 1.8),
          ),
        ],
      ],
    );
  }

  Widget _readingPage(BuildContext context) {
    final colors = AppPalette.of(context), item = c.current;
    final remaining = _displayRemaining(item.id);
    return ColoredBox(
      color: colors.background,
      child: SafeArea(
        child: Column(
          children: [
            _readerToolbar(context),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(
                key: const ValueKey('adhkar-reader-share'),
                tooltip: context.adhkarLabel('مشاركة'),
                onPressed: () => _share(item),
                icon: const Icon(Icons.share_outlined),
              ),
            ),
            if (c.error != null || !c.available)
              _notice(
                context,
                c.error ??
                    context.adhkarLabel(
                      'تغيّر الحساب أو اليوم؛ ارجع لفتح أذكارك الحالية',
                    ),
              ),
            Expanded(
              child: _DhikrTapSelection(
                key: ValueKey('selection-${item.id}'),
                onTap: c.settings.tapText && c.available
                    ? () => _tapReading(item)
                    : null,
                child: GestureDetector(
                  key: ValueKey('dhikr-reading-surface-${item.id}'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: (details) {
                    final speed = details.primaryVelocity ?? 0;
                    if (speed.abs() > 120) {
                      unawaited(c.select(c.cursor + (speed > 0 ? 1 : -1)));
                    }
                  },
                  child: LayoutBuilder(
                    builder: (context, size) => SingleChildScrollView(
                      key: ValueKey('dhikr-page-${item.id}'),
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (size.maxHeight - 40).clamp(
                            0,
                            double.infinity,
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: _readingText(context, item),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Semantics(
                button: true,
                label: context.tr(
                  'adhkar.remaining',
                  args: {
                    'count': adhkarNumber(context, remaining),
                    'total': adhkarNumber(context, c.session.targets[item.id]!),
                  },
                ),
                child: Material(
                  color: remaining == 0
                      ? const Color(0xFFB84949)
                      : const Color(0xFF278B83),
                  borderRadius: BorderRadius.circular(28),
                  child: InkWell(
                    key: ValueKey('count-${item.id}'),
                    borderRadius: BorderRadius.circular(28),
                    onTap: c.available ? () => _tapReading(item) : null,
                    child: SizedBox(
                      height: 76,
                      width: double.infinity,
                      child: Center(
                        child: Text(
                          adhkarNumber(context, remaining),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 40,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _tapReading(DhikrEntry item) async {
    if (!c.available || c.current.id != item.id) return;
    if (_displayRemaining(item.id) > 0) {
      await _count(item);
    } else if (c.cursor < c.items.length - 1) {
      await c.select(c.cursor + 1);
    }
  }

  Future<void> _readingActions() async {
    final item = c.current;
    final action = await _overlay(
      () => showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  c.group.displayTitle(context),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: c.progress),
                Text(
                  context.tr(
                    'adhkar.sessionProgress',
                    args: {
                      'index': adhkarNumber(context, c.cursor + 1),
                      'total': adhkarNumber(context, c.items.length),
                    },
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton(
                      onPressed: c.cursor > 0
                          ? () => Navigator.pop(context, 'previous')
                          : null,
                      child: Text(context.adhkarLabel('السابق')),
                    ),
                    TextButton(
                      onPressed: c.cursor < c.items.length - 1
                          ? () => Navigator.pop(context, 'next')
                          : null,
                      child: Text(context.adhkarLabel('التالي')),
                    ),
                  ],
                ),
                for (final (id, icon, label) in [
                  ('undo', Icons.undo, 'تراجع'),
                  (
                    'save',
                    _saved ? Icons.favorite : Icons.favorite_border,
                    'حفظ',
                  ),
                  ('share', Icons.share_outlined, 'مشاركة'),
                  ('copy', Icons.copy, 'نسخ النص'),
                  ('source', Icons.info_outline, 'المصدر'),
                  if (item.audioUrl != null)
                    ('audio', Icons.headphones_outlined, 'استماع'),
                  ('complete', Icons.check, 'إكمال هذا الذكر'),
                  (
                    'edit',
                    Icons.edit_outlined,
                    item.personal ? 'تعديل الذكر الشخصي' : 'حفظ نسخة شخصية',
                  ),
                  ('restart', Icons.restart_alt, 'بدء العدّ من جديد'),
                  if (c.group.id != 'personal:all')
                    ('group', Icons.list, 'تعديل المجموعة وترتيب الأذكار'),
                ])
                  ListTile(
                    leading: Icon(icon),
                    title: Text(context.adhkarLabel(label)),
                    onTap: () => Navigator.pop(context, id),
                  ),
                QuranPlayerPanel(
                  media: widget.host.widget.controller.media,
                  repository: c.activity.quran.repository!,
                  compact: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || !c.available || action == null) return;
    if (action == 'undo') {
      await c.undo();
    } else if (action == 'next' || action == 'previous') {
      await c.select(c.cursor + (action == 'next' ? 1 : -1));
    } else if (action == 'audio') {
      await widget.host.widget.controller.playExternal([
        QuranAudioTrack(
          id: 'adhkar:${item.id}',
          recitation: 'hisn-ar',
          reciter: context.adhkarLabel('حصن المسلم • التسجيل الأصلي'),
          title: item.title,
          surah: 0,
          url: item.audioUrl!,
          version: c.session.catalogVersion,
          quality: 'المصدر الأصلي',
        ),
      ]);
    } else {
      await _options(action, item);
    }
  }
}
