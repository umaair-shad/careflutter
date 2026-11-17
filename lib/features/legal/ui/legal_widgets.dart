import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';

/// A premium intro block for the long-form legal pages: an uppercase brand
/// eyebrow, a big title, a soft "last updated" pill, and the intro paragraph.
class LegalHeader extends StatelessWidget {
  const LegalHeader({
    super.key,
    required this.eyebrow,
    this.title,
    required this.updated,
    required this.intro,
  });

  final String eyebrow;

  /// Omit when the surrounding AppScreen already shows this title in its
  /// AppBar, so the page heading isn't rendered twice.
  final String? title;
  final String updated;
  final String intro;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(eyebrow.toUpperCase(),
            variant: TypeVariant.caption,
            weight: AppFontWeight.extrabold,
            color: c.brand(600)),
        if (title != null) ...[
          const SizedBox(height: Space.sm),
          AppText(title!,
              variant: TypeVariant.h1, weight: AppFontWeight.extrabold),
        ],
        const SizedBox(height: Space.md),
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
          decoration: BoxDecoration(
            color: c.brand(50),
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: AppText(updated,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.brand(700)),
        ),
        const SizedBox(height: Space.lg),
        AppText(intro, color: c.textMuted),
      ],
    );
  }
}

/// A single legal section rendered as a premium surface card: a bold heading
/// above its paragraphs and/or bullet points.
class LegalSection extends StatelessWidget {
  const LegalSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(title,
              variant: TypeVariant.title, weight: AppFontWeight.bold),
          const SizedBox(height: Space.md),
          ...children,
        ],
      ),
    );
  }
}

/// A readable body paragraph inside a [LegalSection].
class LegalParagraph extends StatelessWidget {
  const LegalParagraph(this.text, {super.key, this.top = 0});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: AppText(text, color: c.textMuted),
    );
  }
}

/// A bullet row inside a [LegalSection]: a small brand dot and wrapped text.
class LegalBullet extends StatelessWidget {
  const LegalBullet(this.text, {super.key, this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : Space.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 9, right: Space.md),
            decoration: BoxDecoration(
              color: c.brand(500),
              shape: BoxShape.circle,
            ),
          ),
          Expanded(child: AppText(text, color: c.textMuted)),
        ],
      ),
    );
  }
}
