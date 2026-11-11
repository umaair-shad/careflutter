import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Lightweight toast via [ScaffoldMessenger], themed to the app. A full
/// animated overlay provider is a later refinement.
class AppToast {
  const AppToast._();

  static void show(BuildContext context, String message, {bool error = false}) {
    final c = context.care;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? c.danger : c.brand(700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          margin: const EdgeInsets.all(Space.lg),
          content: AppText(
            message,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: const Color(0xFFFFFFFF),
          ),
        ),
      );
  }
}
