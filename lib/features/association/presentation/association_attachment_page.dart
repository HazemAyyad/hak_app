import 'association_labels.dart';
import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../account/data/app_session.dart';
import '../../quran/data/quran_sync.dart' show operationId;
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import 'association_guard.dart';

String? associationAttachmentId(dynamic value) {
  if (value is! String) return null;
  return RegExp(
    r'(?:^|/association-media/)([a-fA-F0-9-]{36})$',
  ).firstMatch(value)?.group(1);
}

void openAssociationAttachmentResource(
  BuildContext context,
  AppSession session,
  String path,
) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AssociationGuard(
        session: session,
        account: '${session.profile?['id']}',
        admin: true,
        child: AssociationAttachmentPage(
          session: session,
          id: '',
          resource: path,
          administration: true,
        ),
      ),
    ),
  );
}

void openAssociationAttachment(
  BuildContext context,
  AppSession session,
  String value, {
  bool administration = false,
}) {
  final id = associationAttachmentId(value);
  if (id == null) return;
  final owner = '${session.profile?['id']}';
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AssociationGuard(
        session: session,
        account: owner,
        admin: administration,
        requireAssociation: false,
        child: AssociationAttachmentPage(
          session: session,
          id: id,
          administration: administration,
        ),
      ),
    ),
  );
}

class AssociationAttachmentPage extends StatefulWidget {
  const AssociationAttachmentPage({
    super.key,
    required this.session,
    required this.id,
    this.administration = false,
    this.resource,
  });
  final AppSession session;
  final String id;
  final bool administration;
  final String? resource;
  @override
  State<AssociationAttachmentPage> createState() =>
      _AssociationAttachmentPageState();
}

class _AssociationAttachmentPageState extends State<AssociationAttachmentPage> {
  Map<String, dynamic>? _metadata;
  File? _file;
  File? _downloadFile;
  double? _progress;
  String? _error;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final directory = await getTemporaryDirectory();
      final owner = '${widget.session.profile?['id']}';
      if (!RegExp(r'^[1-9][0-9]*$').hasMatch(owner)) {
        throw StateError('Session changed');
      }
      final folder = Directory('${directory.path}/haq_attachments/$owner');
      await folder.create(recursive: true);
      final file = File('${folder.path}/${operationId()}.bin');
      _downloadFile = file;
      final metadata = await widget.session.downloadAssociationAttachment(
        widget.resource ?? 'media/${widget.id}',
        file.path,
        administration: widget.administration,
        onProgress: (received, total) {
          if (mounted) {
            setState(() => _progress = total > 0 ? received / total : null);
          }
        },
      );
      if (!mounted) {
        await _cleanup();
        return;
      }
      final digest = await sha256.bind(file.openRead()).first;
      if ('$digest' != metadata['sha256']) {
        await file.delete();
        throw StateError('Attachment integrity check failed');
      }
      if (mounted) {
        setState(() {
          _metadata = metadata;
          _file = file;
        });
      }
    } catch (error) {
      await _cleanup();
      if (mounted) setState(() => _error = workspaceError(error));
    }
  }

  Future<void> _cleanup() async {
    try {
      if (_downloadFile != null && await _downloadFile!.exists()) {
        await _downloadFile!.delete();
      }
    } catch (_) {
      /* A pending download is cleaned when its stream finishes. */
    }
  }

  @override
  void dispose() {
    unawaited(_cleanup());
    super.dispose();
  }

  Future<void> _share() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(_file!.path, mimeType: '${_metadata!['mime']}')],
        fileNameOverrides: ['${_metadata!['name']}'],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${_metadata?['name'] ?? 'المرفق'}')),
    body: _error != null
        ? Center(child: Text(_error!))
        : _file == null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(value: _progress),
                const SizedBox(height: 16),
                const AssociationText('جارٍ تنزيل المرفق والتحقق منه…'),
              ],
            ),
          )
        : Column(
            children: [
              Expanded(
                child: '${_metadata!['mime']}'.startsWith('image/')
                    ? InteractiveViewer(
                        child: Center(
                          child: Image.file(
                            _file!,
                            cacheWidth: 1400,
                            errorBuilder: (_, _, _) => const AssociationText(
                              'تعذّرت معاينة الصورة. يمكنك حفظ المرفق.',
                            ),
                          ),
                        ),
                      )
                    : const Center(
                        child: Icon(Icons.insert_drive_file_outlined, size: 90),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${_metadata!['name']} · ${_metadata!['bytes']} بايت',
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.ios_share),
                    label: const AssociationText('حفظ أو مشاركة المرفق'),
                  ),
                ),
              ),
            ],
          ),
  );
}
