import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';

/// A responsive 6-box one-time-code input (built on pinput): smooth focus,
/// paste support, and themed filled/focused/error states.
class OtpField extends StatelessWidget {
  const OtpField({
    super.key,
    this.length = 6,
    required this.onCompleted,
    this.onChanged,
    this.autofocus = true,
    this.hasError = false,
    this.controller,
  });

  final int length;
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final bool hasError;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final text = TextStyle(
      fontFamily: kFontFamily,
      fontSize: 24,
      fontWeight: FontWeight.w700,
      color: c.text,
    );

    final base = PinTheme(
      width: 50,
      height: 58,
      textStyle: text,
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.border),
      ),
    );

    return Pinput(
      length: length,
      controller: controller,
      autofocus: autofocus,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      hapticFeedbackType: HapticFeedbackType.lightImpact,
      defaultPinTheme: base,
      focusedPinTheme: base.copyWith(
        decoration: base.decoration!.copyWith(
          color: c.surface,
          border: Border.all(color: c.focus, width: 2),
          boxShadow: [
            BoxShadow(color: c.focus.withValues(alpha: 0.16), blurRadius: 10),
          ],
        ),
      ),
      submittedPinTheme: base.copyWith(
        decoration: base.decoration!.copyWith(
          color: c.brand(50),
          border: Border.all(color: c.brand(300)),
        ),
      ),
      errorPinTheme: base.copyWith(
        decoration: base.decoration!.copyWith(
          color: c.dangerSoft,
          border: Border.all(color: c.danger, width: 2),
        ),
      ),
      forceErrorState: hasError,
      showCursor: true,
      cursor: Container(width: 2, height: 26, color: c.brand(700)),
      onChanged: onChanged,
      onCompleted: onCompleted,
      separatorBuilder: (_) => const SizedBox(width: Space.sm),
    );
  }
}
