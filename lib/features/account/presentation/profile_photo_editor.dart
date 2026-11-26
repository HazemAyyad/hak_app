import '../../../core/localization/app_localization.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import '../../quran/data/quran_sync.dart';

class ProfilePhotoEditor extends StatefulWidget {
  const ProfilePhotoEditor({super.key, required this.account});
  final QuranAccount account;
  @override
  State<ProfilePhotoEditor> createState() => _ProfilePhotoEditorState();
}

class _ProfilePhotoEditorState extends State<ProfilePhotoEditor> {
  bool _busy = false;
  String? _error;
  Future<void> _pick() async {
    if (_busy) return;
    final owner = widget.account.profile?['id'];
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'صور',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
            mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'org.webmproject.webp',
            ],
          ),
        ],
      );
      if (file == null || !mounted || widget.account.profile?['id'] != owner)
        return;
      if (await file.length() > 2 * 1024 * 1024)
        throw const FormatException('Photo too large');
      final bytes = await file.readAsBytes();
      if (!mounted || widget.account.profile?['id'] != owner) return;
      if (!await widget.account.updatePhoto(
        bytes: bytes,
        filename: file.name,
      )) {
        throw StateError('Upload failed');
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'تعذّر حفظ الصورة. اختر JPG أو PNG أو WebP حتى 2 ميغابايت.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.account,
    builder: (context, _) {
      final url = widget.account.profile?['photo_url'] as String?;
      return Column(
        children: [
          CircleAvatar(
            radius: 36,
            child: url == null
                ? const Icon(Icons.person, size: 42)
                : ClipOval(
                    child: Image.network(
                      url,
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.person, size: 42),
                    ),
                  ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _busy || widget.account.busy ? null : _pick,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(_busy ? 'جارٍ الحفظ…' : 'إضافة أو تغيير الصورة'),
              ),
              if (url != null)
                IconButton(
                  tooltip: context.tr(
                    'requested.removePhoto',
                    fallback: 'إزالة الصورة',
                  ),
                  onPressed: _busy || widget.account.busy
                      ? null
                      : () async {
                          await widget.account.updatePhoto();
                        },
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      );
    },
  );
}
