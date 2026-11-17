import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';

/// The single icon-chip recipe for menu rows and list cards.
///
/// These are the same light/dark tints used by the Today quick tiles and the
/// Home service rows. Using this widget everywhere is what makes the whole app
/// feel designed instead of a few colourful pages followed by grey lists.
enum IconTone { blue, violet, emerald, amber, rose, teal, slate, danger }

class TintedIcon extends StatelessWidget {
  const TintedIcon({
    super.key,
    required this.icon,
    this.tone = IconTone.teal,
    this.size = 40,
  });

  final IconData icon;
  final IconTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final dark = c.isDark;
    final (Color bg, Color fg) = switch (tone) {
      IconTone.blue => dark
          ? (const Color(0xFF172A4A), const Color(0xFF8FB8FF))
          : (const Color(0xFFEFF6FF), const Color(0xFF2563EB)),
      IconTone.violet => dark
          ? (const Color(0xFF2B1B52), const Color(0xFFCBA8FF))
          : (const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
      IconTone.emerald => dark
          ? (const Color(0xFF123F35), const Color(0xFF6EE7B7))
          : (const Color(0xFFECFDF5), const Color(0xFF059669)),
      IconTone.amber => dark
          ? (const Color(0xFF3F2E12), const Color(0xFFF7BE5C))
          : (const Color(0xFFFFFBEB), const Color(0xFFD97706)),
      IconTone.rose => dark
          ? (const Color(0xFF4C1D2B), const Color(0xFFFDA4AF))
          : (const Color(0xFFFFF1F2), const Color(0xFFE11D48)),
      IconTone.teal => (c.brand(50), c.brand(700)),
      IconTone.slate => (c.surfaceMuted, c.textMuted),
      IconTone.danger => (c.dangerSoft, c.feedback('danger700')),
    };

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Icon(icon, size: size * 0.475, color: fg),
    );
  }
}
