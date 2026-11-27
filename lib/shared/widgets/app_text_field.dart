import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Labeled text field, ported from the RN form primitives.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.prefix,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final Widget? prefix;
  final String? errorText;
  final int maxLines;
  final int? minLines;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          AppText(label!,
              variant: TypeVariant.small, weight: AppFontWeight.semibold, color: c.textMuted),
          const SizedBox(height: Space.xs),
        ],
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          inputFormatters: inputFormatters,
          textInputAction: textInputAction,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          autofocus: autofocus,
          maxLines: maxLines,
          minLines: minLines,
          scrollPadding: const EdgeInsets.only(bottom: 80, top: 20),
          style: TextStyle(
              fontFamily: kFontFamily, fontSize: 16, color: c.text),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: prefix,
            errorText: errorText,
          ),
        ),
      ],
    );
  }
}
