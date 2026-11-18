import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Themed toast rendered directly in the root overlay.
///
/// Using the overlay instead of [ScaffoldMessenger] keeps toasts reliable from
/// modal sheets and during route transitions, where a scaffold context can be
/// deactivated before the message is shown.
class AppToast {
  const AppToast._();

  static OverlayEntry? _entry;

  static void show(BuildContext context, String message, {bool error = false}) {
    final colors = context.care;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final overlay = Overlay.of(context);

    _entry?.remove();
    _entry = null;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: Space.lg,
        right: Space.lg,
        bottom: bottomInset + 88,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: () => _remove(entry),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.lg,
                vertical: Space.md,
              ),
              decoration: BoxDecoration(
                color: error ? colors.danger : colors.brand(700),
                borderRadius: BorderRadius.circular(Radii.md),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: AppText(
                message,
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      ),
    );

    _entry = entry;
    overlay.insert(entry);
    unawaited(Future<void>.delayed(const Duration(seconds: 3), () {
      _remove(entry);
    }));
  }

  static void _remove(OverlayEntry entry) {
    if (identical(_entry, entry)) {
      entry.remove();
      _entry = null;
    }
  }
}
