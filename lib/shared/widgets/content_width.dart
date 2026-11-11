import 'package:flutter/material.dart';

/// Phone-like reading width. On wider screens (web, tablet, foldables) content
/// is centered in this column instead of stretching edge to edge, so the app
/// feels designed at every size — not just on a phone.
const double kMaxContentWidth = 448;

/// Centers [child] in a [kMaxContentWidth] column.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = kMaxContentWidth,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
