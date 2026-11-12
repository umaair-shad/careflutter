import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

class SegmentOption<T> {
  const SegmentOption(this.value, this.label);
  final T value;
  final String label;
}

/// Segmented control, ported from RN `Segmented` in `ui.tsx`.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: options.map((o) {
          final on = o.value == value;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(o.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                height: 32,
                alignment: Alignment.center,
                decoration: on
                    ? BoxDecoration(
                        color: c.brand(700),
                        borderRadius: BorderRadius.circular(Radii.sm),
                        boxShadow: [
                          BoxShadow(
                              color: c.brand(700).withValues(alpha: 0.28),
                              blurRadius: 8,
                              offset: const Offset(0, 2)),
                        ],
                      )
                    : null,
                child: AppText(
                  o.label,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: on ? Colors.white : c.textMuted,
                  align: TextAlign.center,
                  maxLines: 1,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
