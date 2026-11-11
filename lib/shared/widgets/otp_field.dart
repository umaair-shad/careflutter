import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';

/// A 6-box one-time-code input. Each digit sits in its own cell; the focused
/// cell gets a teal ring and the filled cells a soft brand tint. Paste of a full
/// code is supported. Calls [onCompleted] when all [length] digits are entered.
class OtpField extends StatefulWidget {
  const OtpField({
    super.key,
    this.length = 6,
    required this.onCompleted,
    this.onChanged,
    this.autofocus = true,
    this.hasError = false,
  });

  final int length;
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final bool hasError;

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  late final TextEditingController _controller = TextEditingController();
  late final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    final digits = v.replaceAll(RegExp(r'\D'), '');
    if (digits != v) {
      _controller.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    }
    setState(() {});
    widget.onChanged?.call(digits);
    if (digits.length == widget.length) widget.onCompleted(digits);
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.text;
    return Stack(
      children: [
        // The real (invisible) input captures keystrokes and paste.
        Opacity(
          opacity: 0,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            autofocus: widget.autofocus,
            keyboardType: TextInputType.number,
            maxLength: widget.length,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: _onChanged,
            showCursor: false,
            decoration: const InputDecoration(counterText: ''),
          ),
        ),
        // The visible boxes.
        GestureDetector(
          onTap: () => _focus.requestFocus(),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(widget.length, (i) {
              final filled = i < value.length;
              final isCurrent = i == value.length && _focus.hasFocus;
              return _Cell(
                digit: filled ? value[i] : '',
                focused: isCurrent,
                filled: filled,
                hasError: widget.hasError,
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.digit,
    required this.focused,
    required this.filled,
    required this.hasError,
  });

  final String digit;
  final bool focused;
  final bool filled;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final border = hasError
        ? c.danger
        : focused
            ? c.focus
            : filled
                ? c.brand(300)
                : c.border;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 46,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? c.brand(50) : c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: border, width: focused || hasError ? 2 : 1),
        boxShadow: focused
            ? [BoxShadow(color: c.focus.withValues(alpha: 0.18), blurRadius: 8)]
            : null,
      ),
      child: Text(
        digit,
        style: TextStyle(
          fontFamily: kFontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: c.text,
        ),
      ),
    );
  }
}
