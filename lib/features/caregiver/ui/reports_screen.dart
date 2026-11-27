import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/tinted_icon.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import '../domain/safety.dart';
import '../domain/visit.dart';

/// GET /caregiver/safety-reports — incidents the caregiver has reported.
final caregiverSafetyReportsProvider =
    FutureProvider.autoDispose<List<SafetyIncidentRow>>((ref) async {
  return ref.watch(caregiverApiProvider).safetyReports();
});

/// The caregiver's recent visits, used to pick the visit a safety report is
/// about (replaces hand-typing a raw visit UUID).
final caregiverReportableVisitsProvider =
    FutureProvider.autoDispose<List<CaregiverVisitListItem>>((ref) async {
  final res =
      await ref.watch(caregiverApiProvider).listVisits(sort: 'desc', limit: 100);
  return res.items;
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _fmtDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final local = d.toLocal();
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}

/// Status chip pairs: soft semantic background, strong semantic foreground.
({Color bg, Color fg, String label}) _statusStyle(
    BuildContext ctx, Translate t, IncidentStatus s) {
  final c = ctx.care;
  switch (s) {
    case IncidentStatus.resolved:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success600'),
        label: t('p4CaregiverB.reports.status.resolved')
      );
    case IncidentStatus.inReview:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4CaregiverB.reports.status.inReview')
      );
    case IncidentStatus.open:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4CaregiverB.reports.status.open')
      );
  }
}

/// Severity tone — the one place per card where colour carries meaning.
({Color bg, Color fg}) _priorityTone(BuildContext ctx, IncidentPriority p) {
  final c = ctx.care;
  return switch (p) {
    IncidentPriority.low => (bg: c.brand(50), fg: c.brand(700)),
    IncidentPriority.medium => (bg: c.accent(50), fg: c.accent(700)),
    IncidentPriority.high =>
      (bg: c.feedback('warning50'), fg: c.feedback('warning700')),
    IncidentPriority.critical =>
      (bg: c.dangerSoft, fg: c.feedback('danger600')),
  };
}

String _priorityLabel(Translate t, IncidentPriority p) => switch (p) {
      IncidentPriority.low => t('p4CaregiverB.reports.priority.low'),
      IncidentPriority.medium => t('p4CaregiverB.reports.priority.medium'),
      IncidentPriority.high => t('p4CaregiverB.reports.priority.high'),
      IncidentPriority.critical => t('p4CaregiverB.reports.priority.critical'),
    };

List<({IncidentPriority value, String label})> _priorityOptions(Translate t) => [
      (value: IncidentPriority.low, label: t('p4CaregiverB.reports.priority.low')),
      (
        value: IncidentPriority.medium,
        label: t('p4CaregiverB.reports.priority.medium')
      ),
      (value: IncidentPriority.high, label: t('p4CaregiverB.reports.priority.high')),
      (
        value: IncidentPriority.critical,
        label: t('p4CaregiverB.reports.priority.critical')
      ),
    ];

/// Safety reports: a list of reported incidents and a "Report an issue" form.
///
/// No teal hero here — the screen is a log, so the single filled teal element
/// is the primary action button itself.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final t = ref.read(translateProvider);
    final ok = await showAppSheet<bool>(
      context: context,
      title: t('p4CaregiverB.reports.dialog.title'),
      body: (_) => const _ReportDialog(),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(caregiverSafetyReportsProvider);
      AppToast.show(
          context, t('p4CaregiverB.reports.reportSubmitted'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverSafetyReportsProvider);
    return AppScreen(
      title: t('p4CaregiverB.reports.title'),
      showBack: true,
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: async.when(
              loading: () => ListView(
                children: List.generate(
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: Space.md),
                    child: Skeleton(height: 104, radius: Radii.xl),
                  ),
                ),
              ),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(caregiverSafetyReportsProvider),
              ),
              data: (items) {
                return RefreshIndicator(
                  color: context.care.brand(700),
                  onRefresh: () async {
                    ref.invalidate(caregiverSafetyReportsProvider);
                    await ref.read(caregiverSafetyReportsProvider.future);
                  },
                  child: items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: Space.xxl),
                            _EmptyReports(t: t),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: Space.lg),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: Space.md),
                          itemBuilder: (_, i) => Entrance(
                            delay: Duration(milliseconds: 50 * (i.clamp(0, 6))),
                            child: _ReportCard(t: t, report: items[i]),
                          ),
                        ),
                );
              },
            ),
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: 'Report issue',
            icon: LucideIcons.flag,
            block: true,
            onPressed: () => _report(context, ref),
          ),
        ],
      ),
    );
  }
}

/// A reported incident: severity chip, what happened, state, and when.
class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.t, required this.report});
  final Translate t;
  final SafetyIncidentRow report;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _statusStyle(context, t, report.status);
    final pt = _priorityTone(context, report.priority);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TintedIcon(
                icon: LucideIcons.flag,
                tone: switch (report.priority) {
                  IncidentPriority.low => IconTone.teal,
                  IncidentPriority.medium => IconTone.amber,
                  IncidentPriority.high => IconTone.rose,
                  IncidentPriority.critical => IconTone.danger,
                },
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppText(report.description,
                    weight: AppFontWeight.bold, maxLines: 3),
              ),
              const SizedBox(width: Space.sm),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
            child: Divider(height: 1, thickness: 1, color: c.border),
          ),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: pt.bg,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.triangleAlert, size: 12, color: pt.fg),
                    const SizedBox(width: 4),
                    AppText(
                      _priorityLabel(t, report.priority),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: pt.fg,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Icon(LucideIcons.calendar, size: 13, color: c.textMuted),
              const SizedBox(width: 5),
              AppText(_fmtDate(report.createdAt),
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                  maxLines: 1),
            ],
          ),
        ],
      ),
    );
  }
}

/// Nothing reported — the good outcome, so it reads reassuring, not empty.
class _EmptyReports extends StatelessWidget {
  const _EmptyReports({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child:
                  Icon(LucideIcons.shieldCheck, size: 30, color: c.brand(700)),
            ),
            const SizedBox(height: Space.md),
            AppText(t('p4CaregiverB.reports.empty.title'),
                variant: TypeVariant.lead,
                weight: AppFontWeight.extrabold,
                align: TextAlign.center),
            const SizedBox(height: 4),
            AppText(t('p4CaregiverB.reports.empty.text'),
                variant: TypeVariant.small,
                color: c.textMuted,
                align: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Collects a safety report. The API requires a visit id and a description; the
/// caregiver picks the visit from a list rather than typing a raw UUID.
class _ReportDialog extends ConsumerStatefulWidget {
  const _ReportDialog();

  @override
  ConsumerState<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<_ReportDialog> {
  final _note = TextEditingController();
  String? _visitId;
  IncidentPriority _priority = IncidentPriority.medium;
  bool _submitted = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Human-readable label for a visit option: patient · date.
  String _visitLabel(CaregiverVisitListItem v) =>
      '${v.patient.name} · ${_fmtDate(v.visit.scheduledDate)}';

  Future<void> _submit() async {
    setState(() => _submitted = true);
    final note = _note.text.trim();
    // POST /caregiver/safety-reports requires a visitId; the note maps to
    // `description`.
    if (_visitId == null || note.isEmpty) {
      setState(() => _error =
          ref.read(translateProvider)('p4CaregiverB.reports.dialog.required'));
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await ref.read(caregiverApiProvider).reportSafety(
            visitId: _visitId!,
            description: note,
            priority: _priority,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final visitsAsync = ref.watch(caregiverReportableVisitsProvider);
    return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            visitsAsync.when(
              loading: () => const Skeleton(height: 52, radius: Radii.md),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () =>
                    ref.invalidate(caregiverReportableVisitsProvider),
              ),
              data: (visits) {
                if (visits.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(Space.md),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.calendarDays,
                            size: 18, color: c.brand(700)),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: AppText(
                              t('p4CaregiverB.reports.dialog.noVisits'),
                              variant: TypeVariant.small,
                              color: c.textMuted),
                        ),
                      ],
                    ),
                  );
                }
                return AppSelectField<String>(
                  label: t('p4CaregiverB.reports.dialog.visit'),
                  title: t('p4CaregiverB.reports.dialog.selectVisit'),
                  placeholder: t('p4CaregiverB.reports.dialog.chooseVisit'),
                  icon: LucideIcons.calendar,
                  value: _visitId,
                  errorText: _submitted && _visitId == null
                      ? t('p4CaregiverB.reports.dialog.selectVisit')
                      : null,
                  options: [
                    for (final v in visits)
                      (value: v.visit.id, label: _visitLabel(v)),
                  ],
                  onChanged: (v) => setState(() => _visitId = v),
                );
              },
            ),
            const SizedBox(height: Space.lg),
            AppSelectField<IncidentPriority>(
              label: t('p4CaregiverB.reports.dialog.priority'),
              value: _priority,
              title: t('p4CaregiverB.reports.dialog.priority'),
              icon: LucideIcons.triangleAlert,
              options: _priorityOptions(t),
              onChanged: (v) => setState(() => _priority = v),
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('p4CaregiverB.reports.dialog.whatHappened'),
              hint: t('p4CaregiverB.reports.dialog.whatHappenedHint'),
              controller: _note,
              keyboardType: TextInputType.multiline,
              errorText: _error,
            ),
            const SizedBox(height: Space.xl),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: t('p4CaregiverB.reports.dialog.cancel'),
                    variant: ButtonVariant.secondary,
                    onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: AppButton(
                    label: _busy
                        ? t('p4CaregiverB.reports.dialog.submitting')
                        : t('p4CaregiverB.reports.dialog.submit'),
                    variant: ButtonVariant.primary,
                    loading: _busy,
                    onPressed: _busy ? null : _submit,
                  ),
                ),
              ],
            ),
          ],
        );
  }
}
