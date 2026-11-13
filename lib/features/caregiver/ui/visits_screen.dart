import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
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

enum _Tab { all, upcoming, past }

/// Terminal statuses sort into the "Past" section; everything else is upcoming.
bool _isPast(VisitStatus s) =>
    s == VisitStatus.completed ||
    s == VisitStatus.cancelled ||
    s == VisitStatus.declined;

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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

/// Scheduled visits with all / upcoming / past tabs, a date filter and a
/// patient-name search — all filtered client-side over the loaded page.
class VisitsScreen extends ConsumerStatefulWidget {
  const VisitsScreen({super.key, this.onOpenVisit});

  /// Called with the tapped visit id. Null until the caregiver router is wired.
  final ValueChanged<String>? onOpenVisit;

  @override
  ConsumerState<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends ConsumerState<VisitsScreen> {
  _Tab _tab = _Tab.all;
  DateTime? _date;
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<CaregiverVisitListItem> _filter(List<CaregiverVisitListItem> items) {
    final q = _query.trim().toLowerCase();
    final dateKey = _date == null ? null : _ymd(_date!);
    final out = [
      for (final it in items)
        if ((_tab == _Tab.all ||
                (_tab == _Tab.upcoming && !_isPast(it.visit.status)) ||
                (_tab == _Tab.past && _isPast(it.visit.status))) &&
            (dateKey == null ||
                it.visit.scheduledDate.startsWith(dateKey)) &&
            (q.isEmpty || it.patient.name.toLowerCase().contains(q)))
          it,
    ];
    // Upcoming ascending by date; everything else newest-first.
    out.sort((a, b) => _tab == _Tab.upcoming
        ? a.visit.scheduledDate.compareTo(b.visit.scheduledDate)
        : b.visit.scheduledDate.compareTo(a.visit.scheduledDate));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverVisitsProvider);
    return AppScreen(
      title: t('p4Caregiver.visits.title'),
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<_Tab>(
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
            options: [
              SegmentOption(_Tab.all, t('p4CgReq.visitsAll')),
              SegmentOption(_Tab.upcoming, t('p4CgReq.visitsUpcoming')),
              SegmentOption(_Tab.past, t('p4CgReq.visitsPast')),
            ],
          ),
          const SizedBox(height: Space.md),
          // Search and the date filter share one row: two stacked full-width
          // fields ate the top of the list on a phone.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 3,
                child: AppTextField(
                  hint: t('p4CgReq.searchHint'),
                  controller: _search,
                  prefix: Icon(LucideIcons.search,
                      size: 18, color: context.care.textMuted),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                flex: 2,
                child: AppDateField(
                  value: _date,
                  placeholder: t('p4CgReq.filterDate'),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(DateTime.now().year + 2),
                  onChanged: (d) => setState(() => _date = d),
                ),
              ),
              if (_date != null) ...[
                const SizedBox(width: Space.sm),
                _ClearDateButton(
                  label: t('p4CgReq.clear'),
                  onTap: () => setState(() => _date = null),
                ),
              ],
            ],
          ),
          const SizedBox(height: Space.md),
          Expanded(
            child: async.when(
              loading: () => ListView(
                children: List.generate(
                  5,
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
                final filtered = _filter(items);
                if (filtered.isEmpty) {
                  return Center(
                    child: EmptyView(
                      icon: LucideIcons.searchX,
                      title: t('p4CgReq.noMatches'),
                      text: t('p4CgReq.noMatchesText'),
                    ),
                  );
                }
                return RefreshIndicator(
                  color: context.care.brand(700),
                  onRefresh: () async =>
                      ref.invalidate(caregiverVisitsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: Space.xl),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Space.md),
                    itemBuilder: (_, i) => Entrance(
                      delay: Duration(milliseconds: 50 * (i.clamp(0, 6))),
                      child: _VisitCard(
                          item: filtered[i], onOpenVisit: widget.onOpenVisit),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ClearDateButton extends StatelessWidget {
  const _ClearDateButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.x, size: 16, color: c.textMuted),
            const SizedBox(width: 4),
            AppText(label,
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: c.textMuted),
          ],
        ),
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
    final name = item.patient.name.isEmpty
        ? t('p4Caregiver.visits.patientFallback')
        : item.patient.name;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.push('/caregiver/visit/${v.id}'),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg + 2),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            // Mint date tile — calm, not a teal gradient block.
            Container(
              width: 54,
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppText(day,
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700),
                      numeric: true),
                  AppText(mon,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.brand(600)),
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
                            variant: TypeVariant.body,
                            weight: AppFontWeight.bold,
                            maxLines: 1),
                      ),
                      const SizedBox(width: Space.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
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
                      Icon(LucideIcons.clock, size: 14, color: c.textMuted),
                      const SizedBox(width: 5),
                      AppText('${v.timeWindowStart} – ${v.timeWindowEnd}',
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          numeric: true),
                      const SizedBox(width: Space.md),
                      Icon(LucideIcons.mapPin, size: 14, color: c.textMuted),
                      const SizedBox(width: 5),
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
            const SizedBox(width: Space.sm),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
