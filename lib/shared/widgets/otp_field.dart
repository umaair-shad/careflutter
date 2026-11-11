import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';

/// A responsive 6-box one-time-code input (built on pinput): smooth focus,
/// auto-advance, backspace, paste, themed states, and a shake on error.
class OtpField extends StatefulWidget {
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
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(covariant OtpField old) {
    super.didUpdateWidget(old);
    if (widget.hasError && !old.hasError) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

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

    final pinput = Pinput(
      length: widget.length,
      controller: widget.controller,
      autofocus: widget.autofocus,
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
      forceErrorState: widget.hasError,
      showCursor: true,
      cursor: Container(width: 2, height: 26, color: c.brand(700)),
      onChanged: widget.onChanged,
      onCompleted: widget.onCompleted,
      separatorBuilder: (_) => const SizedBox(width: Space.sm),
    );

    // pinput needs a Material ancestor (for selection/ink); the auth body isn't
    // wrapped in one, so provide a transparent Material here.
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: _shake,
        builder: (_, child) {
          final t = _shake.value;
          final dx = t == 0 ? 0.0 : math.sin(t * math.pi * 4) * 8 * (1 - t);
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: pinput,
      ),
    );
  }
}
