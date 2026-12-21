import 'association_labels.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:path_provider/path_provider.dart';
import '../../account/data/app_session.dart';
import '../../account/presentation/association_apple_page.dart';
import '../../admin/data/association_store.dart';
import '../../admin/presentation/admin_workspace_page.dart'
    show workspaceError, workspaceConfirm;
import '../data/association_portal_repository.dart';
import 'association_attachment_page.dart';
import 'association_guard.dart';
import 'association_questions.dart';
import 'association_sweet_alert.dart';
import 'association_family_requests_page.dart';

class AssociationProfilePage extends StatefulWidget {
  const AssociationProfilePage({super.key, required this.session});
  final AppSession session;
  @override
  State<AssociationProfilePage> createState() => _AssociationProfilePageState();
}

class _AssociationProfilePageState extends State<AssociationProfilePage> {
  AssociationPortalRepository? _repository;
  Map<String, dynamic>? _data;
  final _answers = <String, dynamic>{};
  final _changed = <String>{};
  final _form = GlobalKey<FormState>();
  String? _error;
  bool _busy = false, _uploading = false;
  bool _allowPop = false, _restoredDraft = false;
  Timer? _draftTimer;
  Uint8List? _photo;
  String? _photoId;
  late final owner = '${widget.session.profile?['id']}';
  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store = await AssociationStore.open(owner);
      if (!mounted) {
        await store.close();
        return;
      }
      _repository = AssociationPortalRepository(widget.session, store);
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _load() async {
    try {
      await _repository!.syncReceipts();
      final data = await _repository!.read('profile');
      final draft = await _repository!.store.cached('portal:profile:draft');
      if (mounted) {
        setState(() {
          _data = data;
          _answers
            ..clear()
            ..addAll(Map<String, dynamic>.from(data['record'] as Map));
          _changed.clear();
          if ((draft?['record'] as Map? ?? {}).isNotEmpty) {
            _answers.addAll(Map<String, dynamic>.from(draft!['record'] as Map));
            _changed.addAll((draft['record'] as Map).keys.cast<String>());
            _data = {...data, '_revision': draft['revision']};
            _restoredDraft = true;
          }
        });
        unawaited(_loadPhoto(data['record']['personal_photo']));
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _loadPhoto(dynamic value) async {
    final id = associationAttachmentId(value);
    if (id == _photoId) return;
    _photoId = id;
    setState(() => _photo = null);
    if (id == null) return;
    Directory? temporary;
    try {
      final root = await getTemporaryDirectory();
      final folder = await root.createTemp('haq-profile-photo-');
      temporary = folder;
      final file = File('${folder.path}/photo');
      final metadata = await widget.session.downloadAssociationAttachment(
        'media/$id',
        file.path,
      );
      if (!(metadata['mime'] as String? ?? '').startsWith('image/')) return;
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != metadata['sha256']) return;
      final bytes = await file.readAsBytes();
      if (mounted && _photoId == id && _repository?.current == true) {
        setState(() => _photo = bytes);
      }
    } catch (_) {
      // The profile remains available when its photo cannot be loaded.
    } finally {
      try {
        await temporary?.delete(recursive: true);
      } on FileSystemException {
        // The operating system can reclaim temporary files.
      }
    }
  }

  Future<void> _changePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AssociationText(
              'تغيير الصورة',
              style: Theme.of(sheet).textTheme.titleLarge,
            ),
            if (Platform.isAndroid || Platform.isIOS)
              ListTile(
                title: const AssociationText('التقاط صورة'),
                leading: const Icon(Icons.photo_camera_outlined),
                onTap: () => Navigator.pop(sheet, ImageSource.camera),
              ),
            ListTile(
              title: const AssociationText('اختيار من المعرض'),
              leading: const Icon(Icons.photo_library_outlined),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet),
              child: const AssociationText('إلغاء'),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted || _repository?.current != true) return;
    setState(() => _uploading = true);
    try {
      final file = source == ImageSource.camera
          ? await ImagePicker().pickImage(
              source: ImageSource.camera,
              maxWidth: 1600,
              imageQuality: 88,
              requestFullMetadata: false,
            )
          : await openFile(
              acceptedTypeGroups: const [
                XTypeGroup(
                  label: 'Images',
                  extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
                  uniformTypeIdentifiers: ['public.image'],
                ),
              ],
            );
      if (file == null || !mounted || _repository?.current != true) return;
      final photo = await _repository!.upload(
        0,
        'personal_photo',
        file,
        startPath: 'profile/transfers',
      );
      if (!mounted || _repository?.current != true) return;
      setState(() {
        _answers['personal_photo'] = photo;
        _changed.add('personal_photo');
        _uploading = false;
      });
      await _save(photoOnly: true);
    } catch (error) {
      if (mounted)
        await showAssociationSweetAlert(context, false, workspaceError(error));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<String?> _upload(String key) async {
    final file = await openFile();
    if (file == null) return null;
    return _repository!.upload(0, key, file, startPath: 'profile/transfers');
  }

  Future<void> _redeemCategoryCode() async {
    var enteredCode = '';
    final code = await showAssociationActionSheet<String>(
      context,
      title: associationEnglishSelected(context)
          ? 'Category access code'
          : 'إدخال كود الفئة',
      content: (ctx) => TextField(
        onChanged: (value) => enteredCode = value,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        maxLength: 16,
        decoration: InputDecoration(
          labelText: associationEnglishSelected(ctx)
              ? 'Category code'
              : 'كود الفئة',
        ),
      ),
      actions: (ctx) => [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const AssociationText('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            if (enteredCode.trim().length == 16)
              Navigator.pop(ctx, enteredCode.trim());
          },
          child: Text(associationEnglishSelected(context) ? 'Add' : 'إضافة'),
        ),
      ],
    );
    if (code == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _repository!.command(
        'POST',
        'profile/category-code',
        {'code': code},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['queued'] == true
                ? associationText(context, 'حُفظ التعديل للمزامنة عند الاتصال.')
                : '${result['category']}',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool photoOnly = false}) async {
    if (_busy ||
        _uploading ||
        (!photoOnly && !_form.currentState!.validate())) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final input = {
        'record': {for (final key in _changed) key: _answers[key]},
        'expected_revision': _data!['_revision'],
      };
      final result = await _repository!.command('PUT', 'profile', input);
      _draftTimer?.cancel();
      await _repository!.store.cache('portal:profile:draft', {});
      if (!mounted) return;
      setState(() {
        _changed.clear();
        _restoredDraft = false;
      });
      if (result['queued'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: AssociationText('حُفظ التعديل للمزامنة عند الاتصال.'),
          ),
        );
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      } else {
        await _repository!.store.cache('portal:profile', result);
        await _load();
      }
    } catch (error) {
      if (mounted) setState(() => _error = workspaceError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    unawaited(_close());
    super.dispose();
  }

  Future<void> _persistDraft() async {
    if (_repository == null || _data == null) return;
    await _repository!.store.cache(
      'portal:profile:draft',
      _changed.isEmpty
          ? {}
          : {
              'revision': _data!['_revision'],
              'record': {for (final key in _changed) key: _answers[key]},
            },
    );
  }

  Future<void> _close() async {
    try {
      await _persistDraft();
    } catch (_) {
      /* The navigation guard keeps the page open if a requested save fails. */
    } finally {
      await _repository?.store.close();
    }
  }

  Future<void> _discard() async {
    if (!await workspaceConfirm(
      context,
      'إلغاء المسودة',
      'تجاهل تعديلاتي المحلية وإعادة تحميل الملف المحفوظ؟',
    )) {
      return;
    }
    _draftTimer?.cancel();
    await _repository!.store.cache('portal:profile:draft', {});
    if (mounted) {
      setState(() {
        _restoredDraft = false;
        _changed.clear();
        _error = null;
      });
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => AssociationGuard(
    session: widget.session,
    account: owner,
    child: PopScope(
      canPop: _allowPop || (!_busy && !_uploading && _changed.isEmpty),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !mounted || _busy || _uploading) return;
        if (await workspaceConfirm(
              context,
              'تعديلات لم تُرسل',
              'مغادرة الملف مع حفظ تعديلاتي كمسودة على هذا الجهاز؟',
            ) &&
            mounted) {
          await _persistDraft();
          if (!mounted) return;
          setState(() => _allowPop = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const AssociationText('ملفي لدى الجمعية')),
        bottomNavigationBar: _data != null && _changed.isNotEmpty
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                  child: FilledButton.icon(
                    onPressed: _busy || _uploading ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const AssociationText('حفظ تعديلاتي'),
                  ),
                ),
              )
            : null,
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_data == null && _error == null)
                const Center(child: CircularProgressIndicator()),
              if (_data != null) ...[
                if (_restoredDraft)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: AssociationText(
                        'استُعيدت مسودة تعديلك من هذا الجهاز. إذا تغيّر الملف أو انتهى تفويض التصحيح، يطلب الحفظ مراجعة التغييرات.',
                      ),
                    ),
                  ),
                if (_changed.isNotEmpty)
                  TextButton(
                    onPressed: _busy || _uploading ? null : _discard,
                    child: const AssociationText(
                      'إلغاء المسودة وإعادة تحميل الملف',
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundImage: _photo == null
                              ? null
                              : MemoryImage(_photo!),
                          child: _photo == null
                              ? const Icon(Icons.person_outline, size: 28)
                              : null,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${_data!['record']['full_name']}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'كود الملف: ${_data!['access_code'] ?? 'لم يُصدر بعد'}',
                        ),
                        if ((_data!['editable_fields'] as List).contains(
                          'personal_photo',
                        ))
                          OutlinedButton.icon(
                            onPressed:
                                _busy || _uploading || _changed.isNotEmpty
                                ? null
                                : _changePhoto,
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const AssociationText('تغيير الصورة'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (associationAppleSupported)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.apple),
                      title: AssociationText('طرق تسجيل الدخول'),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => AssociationGuard(
                            session: widget.session,
                            account: owner,
                            child: AssociationApplePage(
                              session: widget.session,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                const AssociationText(
                  'يمكنك تعديل العنوان وأرقام التواصل مباشرة. أي حقل إضافي يحتاج أن تفتحه الإدارة للتصحيح.',
                ),
                for (final category
                    in (_data!['categories'] as List? ?? [_data!['category']])
                        .whereType<String>())
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(category),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy || _uploading || _changed.isNotEmpty
                      ? null
                      : _redeemCategoryCode,
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: Text(
                    associationEnglishSelected(context)
                        ? 'Enter category code'
                        : 'إدخال كود فئة',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy || _uploading || _changed.isNotEmpty
                      ? null
                      : () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AssociationFamilyRequestsPage(
                                repository: _repository!,
                              ),
                            ),
                          );
                          if (mounted) await _load();
                        },
                  icon: const Icon(Icons.person_add_outlined),
                  label: Text(
                    associationEnglishSelected(context)
                        ? 'Family member requests'
                        : 'طلبات إضافة أفراد الأسرة',
                  ),
                ),
                if (_data!['family'] is List)
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.groups_outlined),
                      title: Text(
                        '${associationText(context, 'أفراد الأسرة')} (${_data!['family'].length})',
                      ),
                      children: [
                        for (final member in _data!['family'])
                          ListTile(
                            title: Text('${member['full_name']}'),
                            subtitle: Text('${member['relation'] ?? ''}'),
                          ),
                      ],
                    ),
                  ),
                if (_data!['_cached_at'] != null)
                  const AssociationText(
                    'تعرض نسخة محفوظة من ملفك. يعتمد الخادم التغييرات بعد الاتصال.',
                  ),
                const SizedBox(height: 20),
                AssociationQuestions(
                  key: ValueKey(_data!['_revision']),
                  fields: [
                    for (final raw in _data!['fields'] as List)
                      Map<String, dynamic>.from(raw as Map),
                  ],
                  answers: _answers,
                  enabled: !_busy,
                  editable: List<String>.from(
                    _data!['editable_fields'] as List,
                  ).toSet(),
                  onChanged: (key, value) => setState(() {
                    _answers[key] = value;
                    _changed.add(key);
                    _draftTimer?.cancel();
                    _draftTimer = Timer(
                      const Duration(milliseconds: 300),
                      () => unawaited(_persistDraft()),
                    );
                  }),
                  upload: _upload,
                  openAttachment: (value) =>
                      openAssociationAttachment(context, widget.session, value),
                  onBusy: (busy) => setState(() => _uploading = busy),
                  onError: (_) => setState(
                    () => _error =
                        'تعذّر رفع الصورة. اختر الملف نفسه لاستكمال الرفع.',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
