import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

/// On-demand preview; opening an editor never starts playback.
class AdminMediaPreview extends StatefulWidget {
  const AdminMediaPreview({
    super.key,
    required this.path,
    this.local = false,
    this.video = false,
  });
  final String path;
  final bool local, video;
  @override
  State<AdminMediaPreview> createState() => _AdminMediaPreviewState();
}

class _AdminMediaPreviewState extends State<AdminMediaPreview> {
  AudioPlayer? _audio;
  VideoPlayerController? _video;
  bool _loading = false, _playing = false;
  String? _error;
  Future<void> _toggle() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.video) {
        if (_video == null) {
          _video = widget.local
              ? VideoPlayerController.file(File(widget.path))
              : VideoPlayerController.networkUrl(Uri.parse(widget.path));
          await _video!.initialize();
        }
        if (!mounted) return;
        _playing ? await _video!.pause() : await _video!.play();
      } else {
        if (_audio == null) {
          _audio = AudioPlayer();
          widget.local
              ? await _audio!.setFilePath(widget.path)
              : await _audio!.setUrl(widget.path);
        }
        if (!mounted) return;
        if (_playing) {
          await _audio!.pause();
        } else {
          _audio!.play().catchError((Object e) {
            if (mounted) setState(() => _error = 'تعذّر تشغيل التسجيل');
          });
        }
      }
      if (mounted) setState(() => _playing = !_playing);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'تعذّر تشغيل المعاينة على هذا الجهاز أو من هذا المصدر',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _audio?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (_video?.value.isInitialized == true)
        AspectRatio(
          aspectRatio: _video!.value.aspectRatio,
          child: VideoPlayer(_video!),
        ),
      OutlinedButton.icon(
        onPressed: _loading ? null : _toggle,
        icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
        label: Text(
          _loading
              ? 'جارٍ التحميل'
              : _playing
              ? 'إيقاف مؤقت'
              : 'تشغيل المعاينة',
        ),
      ),
      if (_error != null) Text(_error!),
    ],
  );
}
