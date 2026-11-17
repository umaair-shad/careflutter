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
/// A slow brand-tinted wash with two drifting glows, an expanding halo behind
/// the mark, an ease-back pop-in and a staggered wordmark reveal. Everything
/// animates transforms/opacity only (cheap on the free-tier device) and the
/// whole effect collapses to the static mark when Reduce Motion is on.
class BrandLoader extends ConsumerStatefulWidget {
  const BrandLoader({super.key, this.fullScreen = true});
  final bool fullScreen;

  @override
  ConsumerState<BrandLoader> createState() => _BrandLoaderState();
}

class _BrandLoaderState extends ConsumerState<BrandLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    if (!ref.read(settingsProvider).reduceMotion) _intro.forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  Widget _glow(Color color, double size, double dx, double dy) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
        transform: Matrix4.translationValues(dx, dy, 0),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final reduce = ref.watch(settingsProvider.select((s) => s.reduceMotion));
    final drive = reduce ? const AlwaysStoppedAnimation<double>(0.4) : _loop;

    final background = AnimatedBuilder(
      animation: drive,
      builder: (context, _) {
        final v = Curves.easeInOut.transform(drive.value);
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  // brand(50) is a pale teal in light mode and a deep teal in
                  // dark mode — the right subtle wash in both schemes.
                  colors: [c.bg, c.brand(50), c.bg],
                ),
              ),
            ),
            if (!reduce) ...[
              Positioned(
                top: -140 + v * 26,
                left: -90 + v * 18,
                child: _glow(c.brand(400).withValues(alpha: 0.20), 300, 0, 0),
              ),
              Positioned(
                bottom: -160 - v * 22,
                right: -70 - v * 16,
                child: _glow(
                    CareColors.accentFixed(400).withValues(alpha: 0.18),
                    320,
                    0,
                    0),
              ),
            ],
          ],
        );
      },
    );

    final mark = AnimatedBuilder(
      animation: reduce ? const AlwaysStoppedAnimation<double>(1) : _intro,
      builder: (context, child) {
        final v = reduce ? 1.0 : Curves.easeOutBack.transform(_intro.value);
        return Opacity(
          opacity: reduce ? 1 : Curves.easeOut.transform(_intro.value),
          child: Transform.scale(scale: v.clamp(0.0, 1.08), child: child),
        );
      },
      child: AnimatedBuilder(
        animation: drive,
        builder: (context, child) {
          final float = reduce ? 0.0 : (drive.value - 0.5) * 8;
          return Transform.translate(
              offset: Offset(0, float), child: child);
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Two soft rings expanding out of the mark — the "pulse".
            if (!reduce)
              for (final phase in [0.0, 0.5])
                AnimatedBuilder(
                  animation: drive,
                  builder: (context, _) {
                    final p = ((drive.value + phase) % 1).clamp(0.0, 1.0);
                    return Transform.scale(
                      scale: 1 + p * 0.5,
                      child: Opacity(
                        opacity: (1 - p) * 0.28,
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: c.brand(500), width: 2),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: c.brand(700).withValues(alpha: c.isDark ? 0.5 : 0.28),
                    blurRadius: 30,
                    spreadRadius: 2,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const LogoMark(size: 68),
            ),
          ],
        ),
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(height: 22),
        if (reduce)
          const Wordmark(size: 20)
        else
          FadeTransition(
            opacity: CurvedAnimation(
              parent: _intro,
              curve: const Interval(0.35, 1, curve: Curves.easeOut),
            ),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.35),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: _intro,
                curve: const Interval(0.35, 1, curve: Curves.easeOutCubic),
              )),
              child: const Wordmark(size: 20),
            ),
          ),
      ],
    );

    if (!widget.fullScreen) return Center(child: content);
    return Stack(
      children: [background, Center(child: content)],
    );
  }
}
