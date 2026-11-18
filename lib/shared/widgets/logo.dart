import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/settings_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/care_colors.dart';
import '../../core/theme/typography.dart';

enum LogoVariant { tile, onDark, onLight }

/// The CareSaath mark: two heart halves meeting at the top, two heads above.
/// Ported from RN `Logo.tsx` (same geometry as the web brand loader). Drawn
/// with a [CustomPainter] so no SVG dependency is needed.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 48, this.variant = LogoVariant.tile});
  final double size;
  final LogoVariant variant;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter(variant)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.variant);
  final LogoVariant variant;

  static const _brand700 = Color(0xFF135C54);
  static const _accent400 = Color(0xFFF5B544);
  static const _white = Color(0xFFFFFFFF);

  Color get _ink => variant == LogoVariant.onLight ? _brand700 : _white;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48.0;
    canvas.scale(s);

    if (variant == LogoVariant.tile) {
      final rrect = RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 48, 48), const Radius.circular(14));
      canvas.drawRRect(rrect, Paint()..color = _brand700);
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final left = Path()
      ..moveTo(24, 38)
      ..cubicTo(16.5, 32.5, 11, 27.8, 11, 22.4)
      ..cubicTo(11, 18.6, 13.8, 16.2, 17, 16.2)
      ..cubicTo(20, 16.2, 22.6, 18, 24, 20.8);
    final right = Path()
      ..moveTo(24, 38)
      ..cubicTo(31.5, 32.5, 37, 27.8, 37, 22.4)
      ..cubicTo(37, 18.6, 34.2, 16.2, 31, 16.2)
      ..cubicTo(28, 16.2, 25.4, 18, 24, 20.8);

    canvas.drawPath(left, stroke..color = _ink);
    canvas.drawPath(right, Paint.from(stroke)..color = _accent400);

    canvas.drawCircle(const Offset(17, 9.6), 3.3, Paint()..color = _ink);
    canvas.drawCircle(const Offset(31, 9.6), 3.3, Paint()..color = _accent400);
  }

  @override
  bool shouldRepaint(covariant _LogoPainter old) => old.variant != variant;
}

/// "Care Saath" wordmark. Always LTR Latin, in both languages.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 22, this.light = false});
  final double size;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final base = TextStyle(
      fontFamily: kFontFamily,
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
    );
    return Text.rich(
      TextSpan(children: [
        TextSpan(
            text: 'Care ',
            style: base.copyWith(color: light ? Colors.white : c.text)),
        TextSpan(
            text: 'Saath',
            style: base.copyWith(
                color: light ? CareColors.accentFixed(400) : c.brand(600))),
      ]),
      textDirection: TextDirection.ltr,
    );
  }
}

/// The branded app-opening moment.
///
/// Just the mark and the wordmark on the plain app background — one quiet
/// fade/scale-in, nothing behind it. No drifting glows, expanding halos or
/// pulsing rings: those read as decoration rather than care. With Reduce
/// Motion on, the mark simply appears at rest.
class BrandLoader extends ConsumerStatefulWidget {
  const BrandLoader({super.key, this.fullScreen = true});
  final bool fullScreen;

  @override
  ConsumerState<BrandLoader> createState() => _BrandLoaderState();
}

class _BrandLoaderState extends ConsumerState<BrandLoader>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void initState() {
    super.initState();
    if (!ref.read(settingsProvider).reduceMotion) _intro.forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final reduce = ref.watch(settingsProvider.select((s) => s.reduceMotion));

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _intro,
          builder: (context, child) {
            final v = reduce ? 1.0 : Curves.easeOut.transform(_intro.value);
            return Opacity(
              opacity: v,
              child: Transform.scale(
                scale: reduce ? 1.0 : 0.94 + v * 0.06,
                child: child,
              ),
            );
          },
          child: const LogoMark(size: 64),
        ),
        const SizedBox(height: 20),
        const Wordmark(size: 20),
      ],
    );

    if (!widget.fullScreen) return Center(child: content);
    return ColoredBox(color: c.bg, child: Center(child: content));
  }
}
