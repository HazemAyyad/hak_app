import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class KeepReadingScreenOn extends StatefulWidget {
  const KeepReadingScreenOn({super.key, required this.child});

  final Widget child;

  @override
  State<KeepReadingScreenOn> createState() => _KeepReadingScreenOnState();
}

class _KeepReadingScreenOnState extends State<KeepReadingScreenOn>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel(
    'com.haqfoundation.haq_app/reading_screen',
  );
  static final _visibleReaders = <_KeepReadingScreenOnState>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _update(state);

  void _update(AppLifecycleState? state) {
    _setVisible(
      TickerMode.valuesOf(context).enabled &&
          (state == null || state == AppLifecycleState.resumed),
    );
  }

  void _setVisible(bool visible) {
    final wasAwake = _visibleReaders.isNotEmpty;
    if (visible) {
      _visibleReaders.add(this);
    } else {
      _visibleReaders.remove(this);
    }
    final keepAwake = _visibleReaders.isNotEmpty;
    if (wasAwake != keepAwake) unawaited(_apply(keepAwake));
  }

  Future<void> _apply(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', enabled);
    } on MissingPluginException {
      // The native override is available on mobile.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setVisible(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
