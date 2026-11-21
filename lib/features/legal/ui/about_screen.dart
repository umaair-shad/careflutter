import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
import '../data/editorial_api.dart';
import 'editorial_html_view.dart';

/// Live About CareSaath screen backed by `GET /api/v1/editorial/pages/about`.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final pageAsync = ref.watch(editorialPageProvider('about'));
    final page = pageAsync.asData?.value;
    final updatedLabel = page?.updatedAt != null
        ? 'Updated ${DateFormat('MMMM yyyy').format(page!.updatedAt!)}'
        : 'CareSaath · Pakistan';

    return AppScreen(
      title: page?.title.isNotEmpty == true ? page!.title : 'About CareSaath',
      showBack: true,
      child: ContentWidth(
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Deep-teal executive banner matching CareSaath web design
            Container(
              padding: const EdgeInsets.all(Space.xl),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    CareColors.brandFixed(900),
                    CareColors.brandFixed(700),
                  ],
                ),
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppText(
                    'Trusted home care, built for Pakistani families.',
                    variant: TypeVariant.h2,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white,
                  ),
                  const SizedBox(height: Space.sm),
                  AppText(
                    updatedLabel,
                    variant: TypeVariant.small,
                    color: CareColors.brandFixed(100),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.xl),

            if (pageAsync.isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: Space.xxl),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (page != null && page.content.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(Space.lg),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Radii.card),
                  border: Border.all(color: c.border),
                ),
                child: EditorialHtmlView(html: page.content),
              )
            else
              Container(
                padding: const EdgeInsets.all(Space.lg),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Radii.card),
                  border: Border.all(color: c.border),
                ),
                child: AppText(
                  'CareSaath connects families across Pakistan with licence-verified nurses, physiotherapists, doctors, and medical caregivers for safe home visits.',
                  color: c.text,
                ),
              ),

            const SizedBox(height: Space.xl),

            // Quick Trust & Legal links
            Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: c.border),
              ),
              child: Column(
                children: [
                  _LinkTile(
                    icon: LucideIcons.shield,
                    label: 'Privacy Policy',
                    onTap: () => context.push('/legal/privacy'),
                  ),
                  Divider(height: 1, thickness: 1, color: c.border),
                  _LinkTile(
                    icon: LucideIcons.fileText,
                    label: 'Terms of Service',
                    onTap: () => context.push('/legal/terms'),
                  ),
                  Divider(height: 1, thickness: 1, color: c.border),
                  _LinkTile(
                    icon: LucideIcons.lifeBuoy,
                    label: 'Help & Contact',
                    onTap: () => context.push('/help'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.xxl),
          ],
        ),
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md + 2,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: c.primaryText),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppText(label, weight: AppFontWeight.semibold),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
