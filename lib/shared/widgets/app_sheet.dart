import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// A bottom sheet in the CareSaath idiom: grab handle, title, body and an
/// optional action row.
///
/// Preferred over a centred [showDialog] for prompts — it rises from the thumb
/// zone, gives the keyboard room (the sheet lifts with `viewInsets`) and leaves
/// the page visible behind it, which reads far better on a phone.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required WidgetBuilder body,
  WidgetBuilder? actions,
  bool isDismissible = true,
}) {
  final c = context.care;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    backgroundColor: Colors.transparent,
    barrierColor: c.scrim,
    builder: (ctx) => Padding(
      // Lift the sheet above the keyboard when a field inside is focused.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.lg,
          Space.lg + MediaQuery.paddingOf(ctx).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.borderStrong,
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              AppText(title,
                  variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                AppText(subtitle,
                    variant: TypeVariant.small, color: c.textMuted),
              ],
              const SizedBox(height: Space.lg),
              body(ctx),
              if (actions != null) ...[
                const SizedBox(height: Space.lg),
                actions(ctx),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
