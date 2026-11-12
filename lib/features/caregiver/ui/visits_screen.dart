import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import '../domain/visit.dart';

/// GET /caregiver/visits — the caregiver's scheduled visits.
final caregiverVisitsProvider =
    FutureProvider.autoDispose<List<CaregiverVisitListItem>>((ref) async {
  final page = await ref.watch(caregiverApiProvider).listVisits(limit: 100);
  return page.items;
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Terminal statuses sort into the "Past" section; everything else is upcoming.
bool _isPast(VisitStatus s) =>
    s == VisitStatus.completed ||
    s == VisitStatus.cancelled ||
    s == VisitStatus.declined;

({Color bg, Color fg, String label}) _statusChip(
    BuildContext ctx, Translate t, VisitStatus s) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.completed:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.completed')
      );
    case VisitStatus.inProgress:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.inProgress')
      );
    case VisitStatus.checkedIn:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.checkedIn')
      );
    case VisitStatus.checkedOut:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.checkedOut')
      );
    case VisitStatus.enRoute:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.enRoute')
      );
    case VisitStatus.confirmed:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.confirmed')
      );
    case VisitStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled')
      );
    case VisitStatus.declined:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.declined')
      );
    case VisitStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.requested')
      );
  }
}

/// Scheduled visits, split into upcoming and past. Tapping a card asks the host
/// to open the visit detail via [onOpenVisit] (routing is wired by the shell).
class VisitsScreen extends ConsumerWidget {
  const VisitsScreen({super.key, this.onOpenVisit});

  /// Called with the tapped visit id. Null until the caregiver router is wired.
  final ValueChanged<String>? onOpenVisit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverVisitsProvider);
    return AppScreen(
      title: t('p4Caregiver.visits.title'),
      scroll: false,
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 96),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(caregiverVisitsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.calendarCheck,
                title: t('p4Caregiver.visits.emptyTitle'),
                text: t('p4Caregiver.visits.emptyText'),
              ),
            );
          }

          final upcoming = [
            for (final it in items)
              if (!_isPast(it.visit.status)) it,
          ]..sort((a, b) =>
              a.visit.scheduledDate.compareTo(b.visit.scheduledDate));
          final past = [
            for (final it in items)
              if (_isPast(it.visit.status)) it,
          ]..sort((a, b) =>
              b.visit.scheduledDate.compareTo(a.visit.scheduledDate));

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(caregiverVisitsProvider),
            child: ListView(
              padding: const EdgeInsets.only(bottom: Space.xl),
              children: [
                if (upcoming.isNotEmpty) ...[
                  SectionHeader(title: t('p4Caregiver.visits.upcoming')),
                  for (var i = 0; i < upcoming.length; i++) ...[
                    Entrance(
                      delay: Duration(milliseconds: 60 * (i.clamp(0, 6))),
                      child: _VisitCard(
                          item: upcoming[i], onOpenVisit: onOpenVisit),
                    ),
                    const SizedBox(height: Space.md),
                  ],
                ],
                if (past.isNotEmpty) ...[
                  if (upcoming.isNotEmpty) const SizedBox(height: Space.md),
                  SectionHeader(title: t('p4Caregiver.visits.past')),
                  for (var i = 0; i < past.length; i++) ...[
                    Entrance(
                      delay: Duration(milliseconds: 60 * (i.clamp(0, 6))),
                      child:
                          _VisitCard(item: past[i], onOpenVisit: onOpenVisit),
                    ),
                    const SizedBox(height: Space.md),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _VisitCard extends ConsumerWidget {
  const _VisitCard({required this.item, this.onOpenVisit});
  final CaregiverVisitListItem item;
  final ValueChanged<String>? onOpenVisit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final v = item.visit;
    final st = _statusChip(context, t, v.status);
    final date = DateTime.tryParse(v.scheduledDate);
    final day = date?.day.toString() ?? '--';
    final mon = date != null ? _months[date.month - 1] : '';
    final name =
        item.patient.name.isEmpty ? t('p4Caregiver.visits.patientFallback') : item.patient.name;

    return PremiumCard(
      onTap: () => context.push('/caregiver/visit/${v.id}'),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [c.brand(600), c.brand(800)],
              ),
              borderRadius: BorderRadius.circular(Radii.md),
              boxShadow: [
                BoxShadow(
                  color: c.brand(700).withValues(alpha: 0.28),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppText(day,
                    variant: TypeVariant.title,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white,
                    numeric: true),
                AppText(mon,
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: Colors.white.withValues(alpha: 0.85)),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppText(name,
                          weight: AppFontWeight.bold, maxLines: 1),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                          color: st.bg,
                          borderRadius: BorderRadius.circular(Radii.pill)),
                      child: AppText(st.label,
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: st.fg),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(LucideIcons.clock, size: 15, color: c.textMuted),
                    const SizedBox(width: 6),
                    AppText('${v.timeWindowStart} – ${v.timeWindowEnd}',
                        variant: TypeVariant.small, color: c.textMuted),
                    const SizedBox(width: Space.md),
                    Icon(LucideIcons.mapPin, size: 15, color: c.textMuted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: AppText(item.address.city,
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          maxLines: 1),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
