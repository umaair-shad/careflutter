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
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.ink(100),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: options.map((o) {
          final on = o.value == value;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(o.value),
              child: Container(
                height: 40,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                alignment: Alignment.center,
                decoration: on
                    ? BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(Radii.sm),
                      )
                    : null,
                child: AppText(
                  o.label,
                  variant: TypeVariant.small,
                  weight: on ? AppFontWeight.bold : AppFontWeight.semibold,
                  color: on ? c.brand(800) : c.ink(500),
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
