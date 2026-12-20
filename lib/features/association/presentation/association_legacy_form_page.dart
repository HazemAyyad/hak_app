import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../admin/presentation/admin_workspace_page.dart' show workspaceError;
import '../data/association_portal_repository.dart';
import 'association_labels.dart';
import 'association_questions.dart';

/// Existing service workflows are rendered inside the authenticated app session,
/// sharing the original web validation, attachments and review records.
class AssociationLegacyFormPage extends StatefulWidget {
  const AssociationLegacyFormPage({
    super.key,
    required this.repository,
    required this.form,
    required this.title,
  });

  final AssociationPortalRepository repository;
  final String form, title;

  @override
  State<AssociationLegacyFormPage> createState() =>
      _AssociationLegacyFormPageState();
}

class _AssociationLegacyFormPageState extends State<AssociationLegacyFormPage> {
  WebViewController? _controller;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  bool _sameOrigin(Uri first, Uri second) =>
      first.scheme == second.scheme &&
      first.host == second.host &&
      first.port == second.port;

  Future<void> _open() async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final access = await widget.repository.session.associationRequest(
        'POST',
        'legacy-forms/${widget.form}/open',
      );
      if (!mounted || !widget.repository.current) return;
      final url = Uri.parse(access['url'] as String);
      final api = Uri.parse(widget.repository.session.dio.options.baseUrl);
      if (url.scheme != 'https' || !_sameOrigin(url, api))
        throw StateError('Invalid service origin');
      final entrySuffix = '/association-app/forms/${widget.form}/open';
      if (!url.path.endsWith(entrySuffix)) {
        throw StateError('Invalid service entry');
      }
      final prefix = url.path.substring(
        0,
        url.path.length - entrySuffix.length,
      );
      String relativePath(Uri target) {
        if (prefix.isNotEmpty && !target.path.startsWith('$prefix/')) return '';
        return target.path
            .substring(prefix.length)
            .replaceFirst(RegExp(r'^/(?:ar/|en/)?'), '');
      }

      final paths = (access['paths'] as List).cast<String>().toSet();
      paths.add(relativePath(url));
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!widget.repository.current) return NavigationDecision.prevent;
            final target = Uri.tryParse(request.url);
            if (target == null || !_sameOrigin(url, target))
              return NavigationDecision.prevent;
            final path = relativePath(target);
            return paths.contains(path)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true)
              setState(() {
                _loading = false;
                _error = error.description;
              });
          },
        ),
      );
      if (controller.platform is AndroidWebViewController) {
        final android = controller.platform as AndroidWebViewController;
        await android.setOnShowFileSelector((params) async {
          if (!mounted || !widget.repository.current) return [];
          final types = params.acceptTypes
              .where((type) => type.contains('/') && type != '*/*')
              .toList();
          final groups = types.isEmpty
              ? <XTypeGroup>[]
              : [XTypeGroup(label: 'Files', mimeTypes: types)];
          final files = params.mode == FileSelectorMode.openMultiple
              ? await openFiles(acceptedTypeGroups: groups)
              : [
                  if (await openFile(acceptedTypeGroups: groups)
                      case final XFile file)
                    file,
                ];
          return [
            for (final file in files)
              file.path.startsWith('content:')
                  ? file.path
                  : Uri.file(file.path).toString(),
          ];
        });
        await android.setGeolocationPermissionsPromptCallbacks(
          onShowPrompt: (params) async {
            final origin = Uri.tryParse(params.origin);
            if (origin == null ||
                !_sameOrigin(url, origin) ||
                !widget.repository.current)
              return const GeolocationPermissionsResponse(
                allow: false,
                retain: false,
              );
            try {
              await associationDeviceLocation();
              return GeolocationPermissionsResponse(
                allow: mounted && widget.repository.current,
                retain: false,
              );
            } catch (_) {
              return const GeolocationPermissionsResponse(
                allow: false,
                retain: false,
              );
            }
          },
        );
      }
      if (!mounted || !widget.repository.current) return;
      setState(() => _controller = controller);
      await controller.loadRequest(
        url,
        headers: {'X-Haq-Form-Ticket': access['ticket'] as String},
      );
    } catch (error) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = workspaceError(error);
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(_error!),
                TextButton(
                  onPressed: _open,
                  child: const AssociationText('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        if (_controller != null)
          Expanded(child: WebViewWidget(controller: _controller!)),
      ],
    ),
  );
}
