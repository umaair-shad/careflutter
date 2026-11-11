import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';

/// One-time-code input. A single numeric field with wide letter spacing (boxed
/// per-digit styling is a P2 polish). Calls [onCompleted] once [length] digits
/// are entered.
class OtpField extends StatefulWidget {
  const OtpField({
    super.key,
    this.length = 6,
    required this.onCompleted,
    this.onChanged,
    this.autofocus = true,
  });

  final int length;
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: widget.length,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: TextStyle(
        fontFamily: kFontFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: 12,
        color: c.text,
      ),
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(vertical: Space.md),
      ),
      onChanged: (v) {
        widget.onChanged?.call(v);
        if (v.length == widget.length) widget.onCompleted(v);
      },
    );
  }
}
