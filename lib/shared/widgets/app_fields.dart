import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// A labelled field that opens a themed sheet/picker on tap. Base for
/// [AppSelectField] and [AppDateField] so every "tap to choose" input looks the
/// same (matches [AppTextField]).
class _TapField extends StatelessWidget {
  const _TapField({
    this.label,
    required this.valueText,
    this.placeholder,
    this.icon,
    this.errorText,
    required this.onTap,
  });

  final String? label;
  final String? valueText;
  final String? placeholder;
  final IconData? icon;
  final String? errorText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final hasValue = valueText != null && valueText!.isNotEmpty;
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          AppText(label!,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.xs),
        ],
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.md),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            decoration: BoxDecoration(
              color: c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(
                  color: hasError ? c.danger : c.border,
                  width: hasError ? 1.5 : 1),
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 19, color: c.textMuted),
                  const SizedBox(width: Space.sm),
                ],
                Expanded(
                  child: AppText(
                    hasValue ? valueText! : (placeholder ?? 'Select'),
                    color: hasValue ? c.text : c.textMuted,
                    maxLines: 1,
                  ),
                ),
                Icon(LucideIcons.chevronDown, color: c.textMuted, size: 20),
              ],
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: Space.xs),
          AppText(errorText!,
              variant: TypeVariant.caption, color: c.feedback('danger700')),
        ],
      ],
    );
  }
}

/// A single-select field that opens a themed bottom sheet of options.
class AppSelectField<T> extends StatelessWidget {
  const AppSelectField({
    super.key,
    this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder,
    this.icon,
    this.errorText,
    this.title,
  });

  final String? label;
  final T? value;
  final List<({T value, String label})> options;
  final ValueChanged<T> onChanged;
  final String? placeholder;
  final IconData? icon;
  final String? errorText;
  final String? title;

  String? get _valueText {
    for (final o in options) {
      if (o.value == value) return o.label;
    }
    return null;
  }

  Future<void> _open(BuildContext context) async {
    final c = context.care;
    final picked = await showModalBottomSheet<T>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.md),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: c.borderStrong, borderRadius: BorderRadius.circular(2)),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: AppText(title!,
                    variant: TypeVariant.title, weight: AppFontWeight.bold),
              )
            else
              const SizedBox(height: Space.sm),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    ListTile(
                      title: AppText(o.label,
                          weight: o.value == value
                              ? AppFontWeight.bold
                              : AppFontWeight.regular,
                          color: o.value == value ? c.brand(700) : c.text),
                      trailing: o.value == value
                          ? Icon(LucideIcons.check, color: c.brand(700))
                          : null,
                      onTap: () => Navigator.of(ctx).pop(o.value),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return _TapField(
      label: label,
      valueText: _valueText,
      placeholder: placeholder,
      icon: icon,
      errorText: errorText,
      onTap: () => _open(context),
    );
  }
}

/// A date field that opens the themed Material date picker. Emits a
/// `YYYY-MM-DD` string via [onChanged].
class AppDateField extends StatelessWidget {
  const AppDateField({
    super.key,
    this.label,
    required this.value,
    required this.onChanged,
    this.placeholder = 'Select a date',
    this.firstDate,
    this.lastDate,
    this.errorText,
  });

  final String? label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String placeholder;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? errorText;

  static const _months = [
    'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
  ];

  Future<void> _open(BuildContext context) async {
    final now = DateTime.now();
    final fd = firstDate ?? DateTime(1920);
    final ld = lastDate ?? now;
    // Clamp the initial date into [firstDate, lastDate] — otherwise
    // showDatePicker asserts and silently fails to open (e.g. a future-only
    // booking field whose default "20 years ago" initial date is < firstDate).
    var init = value ?? DateTime(now.year - 20, now.month, now.day);
    if (init.isBefore(fd)) init = fd;
    if (init.isAfter(ld)) init = ld;
    // The calendar is an English/LTR control. Under the app's global Urdu RTL
    // wrapper its weekday header, chevrons and day grid mirror and dates read
    // backwards, so pin the picker to LTR regardless of UI language.
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: init,
      firstDate: fd,
      lastDate: ld,
      builder: (pickerContext, child) => Directionality(
        textDirection: TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final v = value;
    return _TapField(
      label: label,
      valueText: v == null ? null : '${v.day} ${_months[v.month - 1]} ${v.year}',
      placeholder: placeholder,
      icon: LucideIcons.calendar,
      errorText: errorText,
      onTap: () => _open(context),
    );
  }
}
