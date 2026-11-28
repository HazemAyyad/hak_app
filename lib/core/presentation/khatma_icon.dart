import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The reference khatma symbol, with the current Haq icon color.
class KhatmaIcon extends StatelessWidget {
  const KhatmaIcon({super.key, this.size, this.color});

  static const asset = 'assets/religious/khatma.svg';
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final extent = size ?? theme.size ?? 24;
    return SvgPicture.asset(
      asset,
      width: extent,
      height: extent,
      colorFilter: ColorFilter.mode(
        color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
        BlendMode.srcIn,
      ),
      excludeFromSemantics: true,
    );
  }
}
