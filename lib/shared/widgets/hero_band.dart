import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/care_colors.dart';
import '../../core/theme/spacing.dart';

/// Deep-teal brand band with rounded bottom corners and a faint oversized heart
/// texture bleeding off the trailing edge. Ported from RN `brand.tsx` HeroBand.
class HeroBand extends StatelessWidget {
  const HeroBand({
    super.key,
    required this.child,
    this.overlap = 0,
    this.padding = const EdgeInsets.symmetric(horizontal: Space.xl),
    this.minHeight,
  });

  final Widget child;
  final double overlap;
  final EdgeInsets padding;

  /// Fixed band height (incl. the status-bar inset). Lets the banner scale to
  /// the screen on auth/onboarding pages; null sizes to content (Welcome).
  final double? minHeight;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        padding.left,
        topInset + Space.lg,
        padding.right,
        Space.xxl + overlap,
      ),
      child: child,
    );
    final painted = CustomPaint(painter: _HeartBandPainter(), child: content);
    final band = ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      // A fixed height lets the child fill the band (e.g. a spaceBetween column
      // with nav at top and title at bottom); null sizes to content.
      child: minHeight == null
          ? painted
          : SizedBox(height: minHeight, child: painted),
    );
    // Light status-bar icons over the teal band.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: band,
    );
  }
}

class _HeartBandPainter extends CustomPainter {
  static const _b700 = Color(0xFF135C54);
  static const _b800 = Color(0xFF134A45);
  static const _b950 = Color(0xFF072522);
  static const _accent = Color(0xFFF5B544);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final grad = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [_b700, _b800, _b950],
      stops: [0, 0.55, 1],
    );
    canvas.drawRect(rect, Paint()..shader = grad.createShader(rect));

    // Oversized faint mark bleeding off the trailing edge.
    canvas.save();
    canvas.translate(size.width - 150, -40);
    canvas.scale(6);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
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
    canvas.drawPath(left, Paint.from(stroke)..color = Colors.white.withValues(alpha: 0.07));
    canvas.drawPath(right, Paint.from(stroke)..color = _accent.withValues(alpha: 0.16));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Hero-grade gradient squircle icon (role choice), ported from `FeatureIcon`.
class FeatureIcon extends StatelessWidget {
  const FeatureIcon({
    super.key,
    required this.icon,
    this.tone = FeatureTone.teal,
    this.size = 60,
  });

  final IconData icon;
  final FeatureTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = tone == FeatureTone.teal
        ? [CareColors.brandFixed(500), CareColors.brandFixed(800)]
        : [CareColors.accentFixed(400), CareColors.accentFixed(600)];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.48, color: Colors.white),
    );
  }
}

enum FeatureTone { teal, marigold }
