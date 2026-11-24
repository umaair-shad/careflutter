import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';

/// A responsive 6-box one-time-code input built on a plain [TextField] (no
/// third-party pin package): an invisible field captures the keystrokes while
/// themed boxes render each digit. Auto-advance, backspace, paste, number pad,
/// a focus ring on the active slot, an error state, and a shake on error.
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
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController();
  final FocusNode _focus = FocusNode();
  bool get _ownsController => widget.controller == null;

  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _focus.addListener(() => setState(() {}));
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  String _last = '';
  void _onChanged() {
    final v = _controller.text;
    if (v == _last) {
      setState(() {}); // selection/caret moved; just repaint
      return;
    }
    _last = v;
    setState(() {});
    widget.onChanged?.call(v);
    if (v.length == widget.length) {
      _focus.unfocus();
      widget.onCompleted(v);
    }
  }

  @override
  void didUpdateWidget(covariant OtpField old) {
    super.didUpdateWidget(old);
    if (widget.hasError && !old.hasError) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    if (_ownsController) _controller.dispose();
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final text = _controller.text;

    Widget boxes = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.length, (i) {
            final filled = i < text.length;
            final isActive = _focus.hasFocus &&
                (i == text.length || (i == widget.length - 1 && filled));
            final hasError = widget.hasError;

            Color border;
            Color bg;
            double borderW;
            if (hasError) {
              border = c.danger;
              bg = c.dangerSoft;
              borderW = 2;
            } else if (isActive) {
              border = c.focus;
              bg = c.surface;
              borderW = 2;
            } else if (filled) {
              border = c.brand(300);
              bg = c.brand(50);
              borderW = 1;
            } else {
              border = c.border;
              bg = c.surfaceMuted;
              borderW = 1;
            }

            return Padding(
              padding: EdgeInsets.only(right: i == widget.length - 1 ? 0 : Space.sm),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 46,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: border, width: borderW),
                ),
                child: Text(
                  filled ? text[i] : '',
                  style: TextStyle(
                    fontFamily: kFontFamily,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );

    // Invisible field over the boxes: it holds focus and feeds the keyboard.
    final hiddenField = Positioned.fill(
      child: Opacity(
        opacity: 0,
        child: TextField(
          controller: _controller,
          focusNode: _focus,
          autofocus: false,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          scrollPadding: const EdgeInsets.only(bottom: 80, top: 20),
          enableInteractiveSelection: false,
          showCursor: false,
          cursorWidth: 0,
          style: const TextStyle(color: Colors.transparent, fontSize: 1),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(widget.length),
          ],
          decoration: const InputDecoration(
            border: InputBorder.none,
            counterText: '',
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) {
        final t = _shake.value;
        final dx = t == 0 ? 0.0 : math.sin(t * math.pi * 4) * 8 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _focus.requestFocus(),
        child: Stack(
          children: [boxes, hiddenField],
        ),
      ),
    );
  }
}
