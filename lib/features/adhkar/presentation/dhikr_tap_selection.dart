import 'package:flutter/material.dart';

/// The inner tap recognizer owns counting taps before SelectionArea can turn
/// repeated taps into word/paragraph selection. It yields to native long-press
/// selection and to scrolling/swiping instead of clearing a painted selection.
class DhikrTapSelection extends StatefulWidget {
  const DhikrTapSelection({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<DhikrTapSelection> createState() => _DhikrTapSelectionState();
}

class _DhikrTapSelectionState extends State<DhikrTapSelection> {
  final _selection = GlobalKey<SelectionAreaState>();
  bool _hasSelection = false, _wasSelecting = false;

  void _tap() {
    final selecting = _wasSelecting;
    _selection.currentState?.selectableRegion.hideToolbar();
    _selection.currentState?.selectableRegion.clearSelection();
    if (!selecting) widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) => SelectionArea(
    key: _selection,
    onSelectionChanged: (selection) {
      _hasSelection = selection != null && selection.plainText.isNotEmpty;
    },
    child: Listener(
      onPointerDown: (_) => _wasSelecting = _hasSelection,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: widget.child,
      ),
    ),
  );
}
