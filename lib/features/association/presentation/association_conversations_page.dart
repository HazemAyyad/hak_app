import 'association_voice_call_page.dart';
import 'association_searchable_select.dart';
import 'association_labels.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../../app_refresh.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import '../../account/data/app_session.dart';
import '../../admin/data/association_repository.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import '../../quran/data/quran_sync.dart' show operationId;
import '../data/association_conversations_repository.dart';
import 'association_guard.dart';
import 'association_attachment_page.dart';
import 'association_sweet_alert.dart';

class AssociationCommunicationPage extends StatefulWidget {
  const AssociationCommunicationPage({
    super.key,
    required this.session,
    required this.module,
    this.administration,
    this.threadId,
    this.initialVoiceCall,
    this.staff = false,
  });
  final AppSession session;
  final String module;
  final AssociationRepository? administration;
  final int? threadId;
  final String? initialVoiceCall;
  final bool staff;
  @override
  State<AssociationCommunicationPage> createState() =>
      _AssociationCommunicationPageState();
}

class _AssociationCommunicationPageState
    extends State<AssociationCommunicationPage> {
  AssociationConversationsRepository? _repository;
  AssociationRepository? _ownedAdmin;
  String? _error;
  late final owner = '${widget.session.profile?['id']}';
  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store =
          widget.administration?.store ?? await AssociationStore.open(owner);
      if (!mounted) {
        if (widget.administration == null) await store.close();
        return;
      }
      setState(() {
        if (widget.staff && widget.administration == null) {
          _ownedAdmin = AssociationRepository(widget.session, store);
        }
        _repository = AssociationConversationsRepository(
          widget.session,
          store,
          administration: widget.administration ?? _ownedAdmin,
        );
      });
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  @override
  void dispose() {
    _ownedAdmin?.dispose();
    if (widget.administration == null) unawaited(_repository?.store.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.session,
    account: owner,
    admin: widget.administration != null || widget.staff,
    requireAssociation: widget.module == 'chat',
    child: _repository == null
        ? Scaffold(
            appBar: AppBar(title: const AssociationText('التواصل')),
            body: Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            ),
          )
        : widget.threadId == null
        ? AssociationConversationsList(
            repository: _repository!,
            module: widget.module,
          )
        : AssociationThreadPage(
            repository: _repository!,
            threadId: widget.threadId!,
            initialVoiceCall: widget.initialVoiceCall,
          ),
  );
}

class AssociationConversationsList extends StatefulWidget {
  const AssociationConversationsList({
    super.key,
    required this.repository,
    required this.module,
  });
  final AssociationConversationsRepository repository;
  final String module;
  @override
  State<AssociationConversationsList> createState() =>
      _AssociationConversationsListState();
}

class _AssociationConversationsListState
    extends State<AssociationConversationsList> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false, _loading = true, _archived = false;
  int _page = 1;
  Timer? _timer;
  StreamSubscription<void>? _live;
  AssociationConversationsRepository get repo => widget.repository;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _live = repo.live.changes.listen((_) => unawaited(_load(quiet: true)));
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_load(quiet: true));
      }
    });
  }

  @override
  void dispose() {
    unawaited(_live?.cancel());
    _timer?.cancel();
    super.dispose();
  }

  bool _pullRefreshing = false;

  Future<void> _load({bool quiet = false, bool fromPull = false}) async {
    if (!repo.current) return;
    if (fromPull && (_loading || _busy)) return;
    if (!quiet) {
      setState(() {
        _loading = true;
        _pullRefreshing = fromPull;
      });
    }
    try {
      await repo.sync();
      final supportStatus = !repo.admin && widget.module == 'support'
          ? (_archived ? '&status=closed' : '&status=open')
          : '';
      final data = await repo.read(
        '${repo.admin ? 'records' : 'conversations'}/${widget.module}?page=$_page&archived=${_archived ? 1 : 0}$supportStatus',
      );
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && !quiet) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted && !quiet) {
        setState(() {
          _loading = false;
          _pullRefreshing = false;
        });
      }
    }
  }

  Future<void> _thread(int id) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AssociationGuard(
          session: repo.session,
          account: repo.store.account,
          admin: repo.admin,
          requireAssociation: widget.module == 'chat',
          child: AssociationThreadPage(repository: repo, threadId: id),
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<List<Map<String, dynamic>>?> _pick(
    String endpoint, {
    bool multiple = false,
    List<int> selected = const [],
  }) => showModalBottomSheet<List<Map<String, dynamic>>>(
    context: context,
    isScrollControlled: true,
    builder: (_) => AssociationConversationPicker(
      repository: repo,
      endpoint: endpoint,
      multiple: multiple,
      selected: selected,
    ),
  );

  Future<void> _create() async {
    try {
      await _createImpl();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _createImpl() async {
    if (_busy) return;
    Map<String, dynamic>? input;
    String? path;
    if (!repo.admin && widget.module == 'support') {
      final data = await repo.read('support/categories', cache: false);
      if (!mounted) return;
      var category = (data['items'] as List).firstOrNull?['id'] as int?;
      if (category == null) {
        setState(() => _error = 'لا توجد فئة دعم متاحة حاليًا.');
        return;
      }
      final subject = TextEditingController();
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: const AssociationText('تذكرة دعم جديدة'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AssociationSearchableSelect<int>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    label: AssociationText("القسم المختص"),
                  ),
                  items: [
                    for (final row in data['items'] as List)
                      DropdownMenuItem(
                        value: row['id'] as int,
                        child: Text('${row['name']}'),
                      ),
                  ],
                  onChanged: (value) => update(() => category = value),
                ),
                TextField(
                  controller: subject,
                  decoration: const InputDecoration(
                    label: AssociationText("موضوع المشكلة *"),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const AssociationText('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (subject.text.trim().isNotEmpty) Navigator.pop(ctx, true);
                },
                child: const AssociationText('فتح التذكرة'),
              ),
            ],
          ),
        ),
      );
      if (accepted == true) {
        input = {'category_id': category, 'subject': subject.text.trim()};
        path = 'support/start';
      }
      subject.dispose();
    } else if (!repo.admin) {
      final rows = await _pick('chat/contacts');
      if (rows?.isNotEmpty == true) {
        input = {'staff_account_id': rows!.first['id']};
        path = 'chat/start';
      }
    } else {
      final kind = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const AssociationText('محادثة جديدة'),
          children: [
            for (final option in const {
              'staff': 'مع موظف',
              'beneficiary': 'مع مستفيد',
              'group': 'مجموعة موظفين',
            }.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, option.key),
                child: Text(option.value),
              ),
          ],
        ),
      );
      if (kind == null || !mounted) return;
      final rows = await _pick(
        kind == 'beneficiary'
            ? 'conversation-beneficiaries'
            : 'conversation-peers?module=chat',
        multiple: kind == 'group',
      );
      if (rows?.isEmpty != false || !mounted) return;
      final subject = TextEditingController(
        text: kind == 'group'
            ? ''
            : '${rows!.first['label'] ?? rows.first['name']}',
      );
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(kind == 'group' ? 'اسم المجموعة' : 'عنوان المحادثة'),
          content: TextField(controller: subject),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const AssociationText('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (subject.text.trim().isNotEmpty) Navigator.pop(ctx, true);
              },
              child: const AssociationText('إنشاء'),
            ),
          ],
        ),
      );
      if (accepted == true) {
        input = {
          'subject': subject.text.trim(),
          'kind': kind == 'group' ? 'group' : 'direct',
          'members': [for (final row in rows!) row['id']],
          if (kind == 'beneficiary') 'beneficiary_account_id': rows.first['id'],
        };
        path = 'chat/threads';
      }
      subject.dispose();
    }
    if (input == null || path == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await repo.submit(path, input);
      if (!mounted) return;
      if (result['queued'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: AssociationText(
              'حُفظ طلب فتح المحادثة. تظهر بعد تأكيد المزامنة.',
            ),
          ),
        );
      } else {
        await _thread(result['record']['id'] as int);
      }
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grant() async {
    try {
      await _grantImpl();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _grantImpl() async {
    final owner = await _pick('conversation-beneficiaries');
    if (owner?.isNotEmpty != true || !mounted) return;
    final staff = await _pick('conversation-peers?module=chat');
    if (staff?.isNotEmpty != true || !mounted) return;
    final grant = await repo.read(
      'chat/grants?beneficiary_account_id=${owner!.first['id']}&staff_account_id=${staff!.first['id']}',
      cache: false,
    );
    if (!mounted) return;
    final reason = TextEditingController();
    var active = grant['active'] == true;
    var allowVoice = grant['allow_voice_start'] == true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const AssociationText('تفويض تواصل المستفيد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${owner!.first['label']}'),
              Text('الموظف: ${staff!.first['label']}'),
              SwitchListTile(
                title: const AssociationText('السماح بالتواصل'),
                value: active,
                onChanged: (value) => update(() {
                  active = value;
                  if (!active) allowVoice = false;
                }),
              ),
              SwitchListTile(
                title: const AssociationText('السماح للمستفيد ببدء المكالمات'),
                value: active && allowVoice,
                onChanged: active
                    ? (value) => update(() => allowVoice = value)
                    : null,
              ),
              TextField(
                controller: reason,
                decoration: const InputDecoration(
                  label: AssociationText("سبب التفويض أو الإيقاف *"),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const AssociationText('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (reason.text.trim().length >= 3) Navigator.pop(ctx, true);
              },
              child: const AssociationText('حفظ التفويض'),
            ),
          ],
        ),
      ),
    );
    final explanation = reason.text.trim();
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await repo.submit('chat/grants', {
        'beneficiary_account_id': owner!.first['id'],
        'staff_account_id': staff!.first['id'],
        'active': active,
        'allow_voice_start': allowVoice,
        'reason': explanation,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: AssociationText('حُفظ إجراء التفويض.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final support = !repo.admin && widget.module == 'support';
    final items = _data?['items'] as List? ?? [];
    final active = support && !_archived
        ? items.where((row) => row['status'] == 'open').firstOrNull
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.module == 'support' ? 'الدعم الفني' : 'المحادثات'),
        actions: [
          if (!support)
            IconButton(
              tooltip: _archived ? 'المحادثات النشطة' : 'الأرشيف',
              onPressed: () {
                setState(() {
                  _archived = !_archived;
                  _page = 1;
                });
                unawaited(_load());
              },
              icon: Icon(
                _archived ? Icons.forum_outlined : Icons.archive_outlined,
              ),
            ),
          if (repo.admin &&
              widget.module == 'chat' &&
              repo.session.can('association.chat.grant'))
            IconButton(
              tooltip: 'تفويض تواصل مستفيد',
              onPressed: _busy ? null : _grant,
              icon: const Icon(Icons.person_add_alt_1),
            ),
        ],
      ),
      floatingActionButton:
          (!repo.admin && (!support || (!_archived && active == null))) ||
              widget.module == 'chat' &&
                  repo.session.can('association.chat.create')
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _create,
              icon: const Icon(Icons.add_comment_outlined),
              label: Text(
                widget.module == 'support' ? 'تذكرة جديدة' : 'محادثة جديدة',
              ),
            )
          : null,
      body: AppRefreshRegion(
        onRefresh: () => _load(fromPull: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          children: [
            if (support) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: AssociationText('التذكرة الحالية'),
                  ),
                  ButtonSegment(
                    value: true,
                    label: AssociationText('التذاكر السابقة'),
                  ),
                ],
                selected: {_archived},
                onSelectionChanged: _loading
                    ? null
                    : (selection) {
                        setState(() {
                          _archived = selection.single;
                          _page = 1;
                          _data = null;
                        });
                        unawaited(_load());
                      },
              ),
              const SizedBox(height: 12),
              if (active != null)
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AssociationText('تذكرة مفتوحة'),
                        Text(
                          '${active['subject']}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => _thread(active['id'] as int),
                          child: const AssociationText('عرض التذكرة'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if ((_loading || _busy) && !_pullRefreshing)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_data?['_cached_at'] != null)
              const AssociationText(
                'نسخة محفوظة دون اتصال. الرسائل الجديدة تتزامن عند عودة الاتصال.',
              ),
            if (!_loading && (_data?['items'] as List? ?? []).isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: AssociationText('لا توجد محادثات هنا.'),
              ),
            for (final row in items.where((row) => row != active))
              Card(
                child: ListTile(
                  title: Text('${row['subject']}'),
                  subtitle: Text(
                    '${row['status'] == 'open' ? 'مفتوحة' : 'مغلقة'} · ${row['updated_at']}',
                  ),
                  leading: Icon(
                    row['kind'] == 'support'
                        ? Icons.headset_mic_outlined
                        : row['kind'] == 'group'
                        ? Icons.groups_outlined
                        : Icons.chat_bubble_outline,
                  ),
                  trailing: (row['unread'] as num? ?? 0) > 0
                      ? Badge(label: Text('${row['unread']}'))
                      : const Icon(Icons.chevron_left),
                  onTap: () => _thread(row['id'] as int),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: _page > 1
                      ? () {
                          _page--;
                          unawaited(_load());
                        }
                      : null,
                  child: const AssociationText('السابق'),
                ),
                TextButton(
                  onPressed: _data?['has_more'] == true
                      ? () {
                          _page++;
                          unawaited(_load());
                        }
                      : null,
                  child: const AssociationText('التالي'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AssociationThreadPage extends StatefulWidget {
  const AssociationThreadPage({
    super.key,
    required this.repository,
    required this.threadId,
    this.initialVoiceCall,
  });
  final AssociationConversationsRepository repository;
  final int threadId;
  final String? initialVoiceCall;
  @override
  State<AssociationThreadPage> createState() => _AssociationThreadPageState();
}

class _AssociationThreadPageState extends State<AssociationThreadPage>
    with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Map<String, dynamic>? _thread;
  final _messages = <int, Map<String, dynamic>>{};
  final _dateGroups = <DateTime, GlobalKey>{};
  final _files = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _pending = [];
  String? _error;
  bool _busy = false, _loading = true, _polling = false, _more = false;
  Timer? _timer, _draftTimer, _typing;
  StreamSubscription<void>? _live;
  bool _refreshAfterLoad = false, _voiceOpen = false;
  String? _presentedVoice;
  Future<void> _drafts = Future.value();
  String? _clientId;
  AssociationConversationsRepository get repo => widget.repository;
  String get path => 'threads/${widget.threadId}';
  String get draft =>
      'thread:draft:${repo.admin ? 'admin' : 'portal'}:${widget.threadId}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadDraft());
    unawaited(_load());
    _live = repo.live.changes.listen((_) {
      if (_polling) {
        _refreshAfterLoad = true;
      } else {
        unawaited(_load(quiet: true));
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_load(quiet: true));
      }
    });
  }

  Future<void> _loadDraft() async {
    try {
      final saved = await repo.store.cached(draft);
      if (mounted && saved != null) {
        setState(() {
          _text.text = saved['body'] as String? ?? '';
          _files.addAll([
            for (final raw in saved['files'] as List? ?? [])
              Map<String, dynamic>.from(raw as Map),
          ]);
          _clientId = saved['client_id'] as String?;
        });
      }
    } catch (_) {
      /* Preserve a live draft if it cannot be restored. */
    }
  }

  Future<void> _saveDraft() {
    final input = {
      'body': _text.text,
      'files': [..._files],
      'client_id': _clientId,
    };
    return _drafts = _drafts
        .catchError((Object _) {})
        .then((_) => repo.store.cache(draft, input));
  }

  Future<void> _load({bool quiet = false, bool older = false}) async {
    if (_polling || !repo.current) return;
    _polling = true;
    try {
      if (!older) await repo.sync();
      final first = _messages.keys.isEmpty
          ? null
          : _messages.keys.reduce((a, b) => a < b ? a : b);
      final data = await repo.read(
        '$path${older && first != null ? '?before=$first' : ''}',
      );
      final pending = await repo.pending(widget.threadId);
      if (!mounted || !repo.current) return;
      final nearBottom =
          !_scroll.hasClients ||
          _scroll.position.maxScrollExtent - _scroll.position.pixels < 120;
      setState(() {
        _thread = Map<String, dynamic>.from(data['record'] as Map);
        for (final raw in data['messages'] as List) {
          final row = Map<String, dynamic>.from(raw as Map);
          _messages[row['id'] as int] = row;
        }
        _pending = pending;
        if (older || first == null) _more = data['has_more'] == true;
        _loading = false;
        _error = null;
      });
      final voice = _thread?['voice_call'] as Map?;
      if ((['invited', 'ringing'].contains(voice?['participant_status']) ||
              (voice != null && voice['id'] == widget.initialVoiceCall)) &&
          _presentedVoice != voice?['id'] &&
          (voice?['id'] == widget.initialVoiceCall ||
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed) &&
          ModalRoute.of(context)?.isCurrent == true) {
        _presentedVoice = voice!['id'] as String;
        unawaited(_voiceCall());
      }
      if (!older && nearBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
      if (data['_cached_at'] == null &&
          _messages.isNotEmpty &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        final last = _messages.keys.reduce((a, b) => a > b ? a : b);
        await repo.transient('$path/presence', {
          if (!older && nearBottom && ModalRoute.of(context)?.isCurrent == true)
            'read_through': last,
          'delivered_through': last,
        });
      }
    } catch (error) {
      if (error is DioException &&
          [401, 403, 404].contains(error.response?.statusCode) &&
          mounted) {
        setState(() {
          _thread = null;
          _messages.clear();
          _pending = [];
          _error = 'لم تعد هذه المحادثة متاحة ضمن صلاحياتك.';
          _loading = false;
        });
      } else if (mounted && !quiet) {
        setState(() {
          _error = workspaceError(error);
          _loading = false;
        });
      }
    } finally {
      _polling = false;
      if (_refreshAfterLoad && mounted) {
        _refreshAfterLoad = false;
        unawaited(_load(quiet: true));
      }
    }
  }

  void _changed() {
    _clientId = null;
    _draftTimer?.cancel();
    _draftTimer = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_saveDraft()),
    );
    if (_typing?.isActive != true || _text.text.isEmpty) {
      _typing?.cancel();
      _typing = Timer(const Duration(seconds: 5), () {});
      unawaited(
        repo
            .transient('$path/presence', {'typing': _text.text.isNotEmpty})
            .catchError((Object _) => <String, dynamic>{}),
      );
    }
  }

  Future<void> _send() async {
    if (_busy ||
        _thread?['can_send'] != true ||
        _text.text.trim().isEmpty && _files.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    _clientId ??= operationId();
    try {
      await _saveDraft();
      await repo.submit('$path/messages', {
        'client_id': _clientId,
        'body': _text.text.trim().isEmpty ? null : _text.text.trim(),
        'attachments': [for (final file in _files) file['url']],
      });
      if (!mounted) return;
      _draftTimer?.cancel();
      setState(() {
        _text.clear();
        _files.clear();
        _clientId = null;
      });
      await _saveDraft();
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _file() async {
    if (_busy) return;
    String? source = 'file';
    if (!repo.admin) {
      source = await showAssociationActionSheet<String>(
        context,
        title: associationText(context, 'إرفاق ملف'),
        content: (sheet) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!kIsWeb &&
                [
                  TargetPlatform.android,
                  TargetPlatform.iOS,
                ].contains(defaultTargetPlatform))
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const AssociationText('الكاميرا'),
                onTap: () => Navigator.pop(sheet, 'camera'),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const AssociationText('الصور'),
              onTap: () => Navigator.pop(sheet, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_outlined),
              title: const AssociationText('الملفات'),
              onTap: () => Navigator.pop(sheet, 'file'),
            ),
          ],
        ),
        actions: (_) => const [],
      );
    }
    if (source == null || !mounted || !repo.current) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = switch (source) {
        'camera' => await ImagePicker().pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          imageQuality: 88,
          requestFullMetadata: false,
        ),
        'gallery' => await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'Images',
              extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
              uniformTypeIdentifiers: ['public.image'],
            ),
          ],
        ),
        _ => await openFile(),
      };
      if (file == null || !mounted || !repo.current) return;
      final upload = await repo.upload(
        file,
        widget.threadId,
        _thread!['kind'] == 'support' ? 'support' : 'chat',
      );
      if (mounted) setState(() => _files.add(upload));
      await _saveDraft();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${workspaceError(error)} الرسائل الصوتية غير متاحة. يمكنك اختيار الملف نفسه لاستكمال الرفع.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(String action, {int? messageId}) async {
    List<Map<String, dynamic>>? picked;
    if (['assign', 'transfer', 'members'].contains(action)) {
      picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
        context: context,
        isScrollControlled: true,
        builder: (_) => AssociationConversationPicker(
          repository: repo,
          endpoint:
              'conversation-peers?module=${_thread!['kind'] == 'support' ? 'support' : 'chat'}',
          multiple: action == 'members',
          selected: action == 'members'
              ? [
                  for (final row in _thread!['members'] as List)
                    row['account_id'] as int,
                ]
              : [],
        ),
      );
      if (picked?.isNotEmpty != true || !mounted) return;
    }
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_actionLabel(action)),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            label: AssociationText("سبب الإجراء *"),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const AssociationText('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().length >= 3) Navigator.pop(ctx, true);
            },
            child: const AssociationText('تأكيد'),
          ),
        ],
      ),
    );
    final explanation = reason.text.trim();
    reason.dispose();
    if (accepted != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.submit('$path/action', {
        'action': action,
        'reason': explanation,
        'expected_revision': _thread!['_revision'],
        'message_id': ?messageId,
        if (picked != null && action == 'members')
          'members': [for (final row in picked) row['id']],
        if (picked != null && action != 'members')
          'staff_account_id': picked.first['id'],
      });
      if (!mounted) return;
      if (['assign', 'transfer'].contains(action)) {
        Navigator.pop(context);
      } else {
        await _load();
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _actionLabel(String action) =>
      const {
        'close': 'إغلاق المحادثة',
        'reopen': 'إعادة فتح المحادثة',
        'transfer': 'تحويل إلى موظف',
        'assign': 'إسناد التذكرة',
        'archive': 'أرشفة المحادثة',
        'delete': 'حذف الرسالة',
        'members': 'أعضاء المجموعة',
      }[action] ??
      action;
  Future<void> _voiceCall() async {
    if (_voiceOpen ||
        (_thread?['voice_enabled'] != true && _thread?['voice_call'] == null))
      return;
    _voiceOpen = true;
    try {
      final existing = _thread?['voice_call'] as Map?;
      final result =
          existing ??
          await repo.transient('$path/voice-calls', {
            'operation_id': operationId(),
          });
      if (!mounted || !repo.current) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AssociationVoiceCallPage(
            repository: repo,
            callId: result['id'] as String,
            initialState: result,
            peerName: (_thread?['members'] as List? ?? [])
                .where((peer) => '${peer['account_id']}' != repo.store.account)
                .map((peer) => '${peer['name'] ?? ''}')
                .where((name) => name.isNotEmpty)
                .join('، '),
            peerOnline: (_thread?['members'] as List? ?? []).any(
              (peer) =>
                  '${peer['account_id']}' != repo.store.account &&
                  peer['online'] == true,
            ),
          ),
        ),
      );
      if (mounted) unawaited(_load(quiet: true));
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      _voiceOpen = false;
    }
  }

  Future<void> _callHistory() async {
    final calls = _thread?['voice_history'] as List? ?? [];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'المكالمات الصوتية',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Expanded(
              child: calls.isEmpty
                  ? const Center(child: AssociationText('لا توجد مكالمات'))
                  : ListView.builder(
                      itemCount: calls.length,
                      itemBuilder: (context, index) =>
                          _callTile(context, calls[index] as Map),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  DateTime _messageTime(Object? value) {
    return (DateTime.tryParse('${value ?? ''}') ?? DateTime.now()).toLocal();
  }

  void _goToDay(DateTime day) {
    final render = _dateGroups[day]?.currentContext?.findRenderObject();
    if (render == null || !_scroll.hasClients) return;
    final viewport = RenderAbstractViewport.maybeOf(render);
    if (viewport == null) return;
    final offset = viewport
        .getOffsetToReveal(render, 0)
        .offset
        .clamp(
          _scroll.position.minScrollExtent,
          _scroll.position.maxScrollExtent,
        )
        .toDouble();
    unawaited(
      _scroll.animateTo(
        offset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  Widget _callTile(BuildContext context, Map call, {bool compact = false}) {
    final outgoing = '${call['caller_id']}' == repo.store.account;
    final missed =
        call['status'] == 'missed' ||
        call['participant_status'] == 'rejected' ||
        call['status'] == 'rejected' ||
        (!outgoing &&
            call['status'] == 'ended' &&
            ['invited', 'ringing'].contains(call['participant_status']));
    final seconds = (call['duration_seconds'] as num?)?.toInt() ?? 0;
    final date = DateTime.tryParse('${call['ringing_at']}')?.toLocal();
    final time = date == null
        ? ''
        : compact
        ? MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(date))
        : '${date.day}/${date.month}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final duration =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    final status = missed
        ? 'لم يتم الرد'
        : call['status'] == 'active'
        ? 'مكالمة جارية'
        : call['status'] == 'ringing'
        ? 'جارٍ الاتصال'
        : call['answered_at'] != null
        ? duration
        : 'انتهت';
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      dense: compact,
      contentPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 10)
          : null,
      horizontalTitleGap: compact ? 8 : null,
      leading: CircleAvatar(
        radius: compact ? 16 : 20,
        backgroundColor: missed ? colors.errorContainer : colors.surface,
        child: Icon(
          missed
              ? Icons.call_missed_rounded
              : outgoing
              ? Icons.call_made_rounded
              : Icons.call_received_rounded,
          color: missed ? Theme.of(context).colorScheme.error : colors.primary,
        ),
      ),
      title: AssociationText(outgoing ? 'مكالمة صادرة' : 'مكالمة واردة'),
      subtitle: Text('$status · $time'),
      trailing: compact || _thread?['voice_enabled'] != true
          ? null
          : IconButton(
              icon: const Icon(Icons.call_outlined),
              tooltip: 'اتصال صوتي',
              onPressed: _voiceCall,
            ),
    );
  }

  Widget _receipt(int message) {
    final peers = [
      for (final row in _thread?['members'] as List? ?? [])
        if ('${row['account_id']}' != repo.store.account) row as Map,
    ];
    final read =
        peers.isNotEmpty &&
        peers.every((row) => (row['read_through'] as num? ?? 0) >= message);
    final delivered =
        peers.isNotEmpty &&
        peers.every(
          (row) => (row['delivered_through'] as num? ?? 0) >= message,
        );
    final theme = Theme.of(context);
    return Tooltip(
      message: associationText(
        context,
        read
            ? 'تمت القراءة'
            : delivered
            ? 'تم التسليم'
            : 'تم الإرسال',
      ),
      child: Icon(
        read || delivered ? Icons.done_all : Icons.done,
        size: 17,
        color: read
            ? (theme.brightness == Brightness.dark
                  ? Colors.lightBlueAccent
                  : Colors.blue.shade800)
            : theme.colorScheme.onPrimaryContainer,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load(quiet: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_live?.cancel());
    _timer?.cancel();
    _draftTimer?.cancel();
    _typing?.cancel();
    unawaited(_saveDraft());
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calls = _thread?['voice_history'] as List? ?? [];
    final rows = <Map<String, dynamic>>[
      ..._messages.values,
      for (final call in calls)
        {
          ...Map<String, dynamic>.from(call as Map),
          '_voice': true,
          'created_at': call['ringing_at'],
        },
    ];
    rows.sort((a, b) {
      final date = _messageTime(
        a['created_at'],
      ).compareTo(_messageTime(b['created_at']));
      if (date != 0) return date;
      if (a['id'] is int && b['id'] is int)
        return (a['id'] as int).compareTo(b['id'] as int);
      return 0;
    });
    final days = <DateTime, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      final time = _messageTime(row['created_at']);
      final day = DateTime(time.year, time.month, time.day);
      days.putIfAbsent(day, () => []).add(row);
    }
    _dateGroups.removeWhere((day, _) => !days.containsKey(day));
    final typingPeers = (_thread?['members'] as List? ?? [])
        .where(
          (peer) =>
              '${peer['account_id']}' != repo.store.account &&
              peer['typing'] == true,
        )
        .toList();
    final actions = List<String>.from(_thread?['actions'] as List? ?? []);
    return Scaffold(
      appBar: AppBar(
        title: Text('${_thread?['subject'] ?? 'المحادثة'}'),
        actions: [
          if (_thread?['voice_history'] != null)
            IconButton(
              tooltip: 'سجل المكالمات',
              onPressed: _callHistory,
              icon: const Icon(Icons.history_rounded),
            ),
          if (_thread?['voice_enabled'] == true ||
              _thread?['voice_call'] != null)
            IconButton(
              tooltip: associationText(context, 'اتصال صوتي'),
              onPressed: _voiceCall,
              icon: Icon(
                _thread?['voice_call'] != null ? Icons.ring_volume : Icons.call,
              ),
            ),
          if (repo.admin && actions.isNotEmpty)
            PopupMenuButton<String>(
              onSelected: (action) => _action(action),
              itemBuilder: (_) => [
                for (final action in [
                  'close',
                  'reopen',
                  'transfer',
                  'assign',
                  'archive',
                  if (_thread?['kind'] == 'group') 'members',
                ])
                  if (actions.contains(action) ||
                      action == 'reopen' && actions.contains('close') ||
                      action == 'members' && actions.contains('transfer'))
                    PopupMenuItem(
                      value: action,
                      child: Text(_actionLabel(action)),
                    ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (_loading || _busy)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_thread != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                (_thread!['members'] as List)
                    .where(
                      (raw) => '${raw['account_id']}' != repo.store.account,
                    )
                    .map(
                      (raw) =>
                          '${raw['name'] ?? ''}${raw['typing'] == true
                              ? ' يكتب…'
                              : raw['online'] == true
                              ? ' · متصل الآن'
                              : raw['last_seen_at'] != null
                              ? ' · آخر ظهور ${raw['last_seen_at']}'
                              : ''}',
                    )
                    .join('، '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              slivers: [
                if (_more)
                  SliverToBoxAdapter(
                    child: TextButton(
                      onPressed: () => _load(older: true),
                      child: const AssociationText('رسائل أقدم'),
                    ),
                  ),
                for (final entry in days.entries)
                  SliverMainAxisGroup(
                    key: _dateGroups.putIfAbsent(entry.key, GlobalKey.new),
                    slivers: [
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _ConversationDateHeader(
                          day: entry.key,
                          onTap: () => _goToDay(entry.key),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.list(
                          children: [
                            for (final row in entry.value)
                              if (row['_voice'] == true)
                                Align(
                                  alignment:
                                      '${row['caller_id']}' ==
                                          repo.store.account
                                      ? AlignmentDirectional.centerEnd
                                      : AlignmentDirectional.centerStart,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth:
                                          (MediaQuery.sizeOf(context).width *
                                                  .66)
                                              .clamp(0.0, 276.0)
                                              .toDouble(),
                                    ),
                                    child: Card(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      elevation: 0,
                                      color:
                                          '${row['caller_id']}' ==
                                              repo.store.account
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.primaryContainer
                                          : Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadiusDirectional.only(
                                              topStart: const Radius.circular(
                                                18,
                                              ),
                                              topEnd: const Radius.circular(18),
                                              bottomStart: Radius.circular(
                                                '${row['caller_id']}' ==
                                                        repo.store.account
                                                    ? 18
                                                    : 5,
                                              ),
                                              bottomEnd: Radius.circular(
                                                '${row['caller_id']}' ==
                                                        repo.store.account
                                                    ? 5
                                                    : 18,
                                              ),
                                            ),
                                      ),
                                      child: _callTile(
                                        context,
                                        row,
                                        compact: true,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Align(
                                  alignment:
                                      '${row['account_id']}' ==
                                          repo.store.account
                                      ? AlignmentDirectional.centerEnd
                                      : AlignmentDirectional.centerStart,
                                  child: GestureDetector(
                                    onLongPress:
                                        repo.admin &&
                                            actions.contains('delete') &&
                                            row['deleted'] != true
                                        ? () => _action(
                                            'delete',
                                            messageId: row['id'] as int,
                                          )
                                        : null,
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        maxWidth: 420,
                                      ),
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.all(13),
                                      decoration: BoxDecoration(
                                        color:
                                            '${row['account_id']}' ==
                                                repo.store.account
                                            ? Theme.of(
                                                context,
                                              ).colorScheme.primaryContainer
                                            : Theme.of(context)
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_thread?['kind'] == 'group')
                                            Text(
                                              '${(_thread!['members'] as List).where((peer) => peer['account_id'] == row['account_id']).firstOrNull?['name'] ?? 'عضو سابق'}',
                                              style: Theme.of(
                                                context,
                                              ).textTheme.labelSmall,
                                            ),
                                          Text(
                                            row['deleted'] == true
                                                ? 'حُذفت هذه الرسالة بواسطة الإدارة.'
                                                : '${row['body'] ?? ''}',
                                          ),
                                          for (final file
                                              in row['attachments'] as List? ??
                                                  [])
                                            TextButton.icon(
                                              onPressed: () =>
                                                  openAssociationAttachment(
                                                    context,
                                                    repo.session,
                                                    '${file['url']}',
                                                    administration: repo.admin,
                                                  ),
                                              icon: const Icon(
                                                Icons.attach_file,
                                              ),
                                              label: Text('${file['name']}'),
                                            ),
                                          Wrap(
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 6,
                                            children: [
                                              Text(
                                                '${row['created_at']}',
                                                style: Theme.of(
                                                  context,
                                                ).textTheme.labelSmall,
                                              ),
                                              if ('${row['account_id']}' ==
                                                      repo.store.account &&
                                                  row['deleted'] != true)
                                                _receipt(row['id'] as int),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ],
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  sliver: SliverList.list(
                    children: [
                      if (typingPeers.isNotEmpty)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 6,
                            ),
                            child: AssociationText(
                              'جاري الكتابة…',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                            ),
                          ),
                        ),
                      for (final row in _pending)
                        Card(
                          child: ListTile(
                            title: Text('${row['input']['body'] ?? 'مرفق'}'),
                            subtitle: Text(
                              row['state'] == 'conflict'
                                  ? 'تحتاج مراجعة — الرسالة محفوظة على الجهاز'
                                  : 'بانتظار المزامنة',
                            ),
                            leading: Icon(
                              row['state'] == 'conflict'
                                  ? Icons.error_outline
                                  : Icons.schedule,
                              color: row['state'] == 'conflict'
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_files.isNotEmpty)
            Wrap(
              children: [
                for (final file in _files)
                  InputChip(
                    label: Text('${file['name']}'),
                    onDeleted: _busy
                        ? null
                        : () {
                            setState(() => _files.remove(file));
                            unawaited(_saveDraft());
                          },
                  ),
              ],
            ),
          if (_thread?['can_send'] == true)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'إرفاق صورة أو ملف',
                      onPressed: _busy ? null : _file,
                      icon: const Icon(Icons.attach_file),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        enabled: !_busy,
                        minLines: 1,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          hintText: 'اكتب رسالة…',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _changed(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'إرسال',
                      onPressed: _busy ? null : _send,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            )
          else if (_thread != null)
            const SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: AssociationText(
                  'الإرسال غير متاح حاليًا لهذه المحادثة. يبقى السجل محفوظًا.',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AssociationConversationPicker extends StatefulWidget {
  const AssociationConversationPicker({
    super.key,
    required this.repository,
    required this.endpoint,
    this.multiple = false,
    this.selected = const [],
  });
  final AssociationConversationsRepository repository;
  final String endpoint;
  final bool multiple;
  final List<int> selected;
  @override
  State<AssociationConversationPicker> createState() =>
      _AssociationConversationPickerState();
}

class _AssociationConversationPickerState
    extends State<AssociationConversationPicker> {
  final _selected = <int, Map<String, dynamic>>{};
  List<Map<String, dynamic>> _rows = [];
  int _page = 1, _generation = 0;
  String _query = '';
  String? _error;
  bool _more = false;
  Timer? _timer;
  StreamSubscription<void>? _live;
  @override
  void initState() {
    super.initState();
    for (final id in widget.selected) {
      _selected[id] = {'id': id, 'label': 'حساب رقم $id'};
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final endpoint =
          '${widget.endpoint}${widget.endpoint.contains('?') ? '&' : '?'}q=${Uri.encodeQueryComponent(_query)}&page=$_page';
      final data = await widget.repository.read(endpoint);
      if (mounted && generation == _generation) {
        setState(() {
          _rows = [
            for (final row in data['items'] as List)
              Map<String, dynamic>.from(row as Map),
          ];
          _more = data['has_more'] == true;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = workspaceError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                label: AssociationText("بحث واختيار"),
              ),
              onChanged: (value) {
                _query = value;
                _page = 1;
                _timer?.cancel();
                _timer = Timer(const Duration(milliseconds: 400), _load);
              },
            ),
          ),
          if (_error != null) Text(_error!),
          Expanded(
            child: ListView(
              children: [
                for (final row in _rows)
                  CheckboxListTile(
                    title: Text('${row['label'] ?? row['name']}'),
                    subtitle: row.containsKey('online')
                        ? Text(
                            row['online'] == true
                                ? 'نشط مؤخرًا'
                                : row['last_seen_at'] == null
                                ? 'آخر ظهور غير متاح'
                                : "آخر ظهور: ${row['last_seen_at']}",
                          )
                        : null,
                    value: _selected.containsKey(row['id']),
                    onChanged: (checked) {
                      if (!widget.multiple) {
                        Navigator.pop(context, [row]);
                        return;
                      }
                      setState(() {
                        checked == true
                            ? _selected[row['id'] as int] = row
                            : _selected.remove(row['id']);
                      });
                    },
                  ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _page > 1
                    ? () {
                        _page--;
                        unawaited(_load());
                      }
                    : null,
                child: const AssociationText('السابق'),
              ),
              if (widget.multiple)
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, _selected.values.toList()),
                  child: Text('اختيار (${_selected.length})'),
                ),
              TextButton(
                onPressed: _more
                    ? () {
                        _page++;
                        unawaited(_load());
                      }
                    : null,
                child: const AssociationText('التالي'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _ConversationDateHeader extends SliverPersistentHeaderDelegate {
  const _ConversationDateHeader({required this.day, required this.onTap});
  final DateTime day;
  final VoidCallback onTap;
  @override
  double get minExtent => 44;
  @override
  double get maxExtent => 44;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final label = day == today
        ? 'اليوم'
        : day == yesterday
        ? 'أمس'
        : MaterialLocalizations.of(context).formatFullDate(day);
    final theme = Theme.of(context);
    return Center(
      child: Material(
        color: theme.colorScheme.tertiaryContainer,
        elevation: overlapsContent ? 2 : 0,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _ConversationDateHeader oldDelegate) =>
      oldDelegate.day != day || oldDelegate.onTap != onTap;
}
