import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import '../domain/safety.dart';

/// GET /caregiver/safety-reports — incidents the caregiver has reported.
final caregiverSafetyReportsProvider =
    FutureProvider.autoDispose<List<SafetyIncidentRow>>((ref) async {
  return ref.watch(caregiverApiProvider).safetyReports();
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

({Color bg, Color fg, String label}) _statusStyle(
    BuildContext ctx, IncidentStatus s) {
  final c = ctx.care;
  switch (s) {
    case IncidentStatus.resolved:
      return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: 'Resolved');
    case IncidentStatus.inReview:
      return (bg: c.feedback('info50'), fg: c.feedback('info700'), label: 'In review');
    case IncidentStatus.open:
      return (bg: c.accent(50), fg: c.accent(700), label: 'Open');
  }
}

String _priorityLabel(IncidentPriority p) => switch (p) {
      IncidentPriority.low => 'Low',
      IncidentPriority.medium => 'Medium',
      IncidentPriority.high => 'High',
      IncidentPriority.critical => 'Critical',
    };

const _priorityOptions = <({IncidentPriority value, String label})>[
  (value: IncidentPriority.low, label: 'Low'),
  (value: IncidentPriority.medium, label: 'Medium'),
  (value: IncidentPriority.high, label: 'High'),
  (value: IncidentPriority.critical, label: 'Critical'),
];

/// Safety reports: a list of reported incidents and a "Report an issue" form.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _ReportDialog(),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(caregiverSafetyReportsProvider);
      AppToast.show(context, 'Report submitted');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(caregiverSafetyReportsProvider);
    return AppScreen(
      title: 'Safety reports',
      showBack: true,
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            label: 'Report an issue',
            icon: LucideIcons.flag,
            block: true,
            onPressed: () => _report(context, ref),
          ),
          const SizedBox(height: Space.lg),
          Expanded(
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
                onRetry: () => ref.invalidate(caregiverSafetyReportsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const Center(
                    child: EmptyView(
                      icon: LucideIcons.shield,
                      title: 'No reports',
                      text: 'Issues you report will appear here.',
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(caregiverSafetyReportsProvider),
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                    itemBuilder: (_, i) => _ReportCard(report: items[i]),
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

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report});
  final SafetyIncidentRow report;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _statusStyle(context, report.status);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppText(report.description,
                    weight: AppFontWeight.semibold, maxLines: 2),
              ),
              const SizedBox(width: Space.sm),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                    color: st.bg, borderRadius: BorderRadius.circular(999)),
                child: AppText(st.label,
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: st.fg),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Icon(LucideIcons.triangleAlert, size: 16, color: c.textMuted),
              const SizedBox(width: 4),
              AppText('${_priorityLabel(report.priority)} priority',
                  variant: TypeVariant.small, color: c.textMuted),
              const Spacer(),
              Icon(LucideIcons.calendar, size: 16, color: c.textMuted),
              const SizedBox(width: 4),
              AppText(_fmtDate(report.createdAt),
                  variant: TypeVariant.small, color: c.textMuted),
            ],
          ),
        ],
      ),
    );
  }
}

/// Collects a safety report. The API requires a visit id and a description.
class _ReportDialog extends ConsumerStatefulWidget {
  const _ReportDialog();

  @override
  ConsumerState<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<_ReportDialog> {
  final _visitId = TextEditingController();
  final _note = TextEditingController();
  IncidentPriority _priority = IncidentPriority.medium;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _visitId.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final visitId = _visitId.text.trim();
    final note = _note.text.trim();
    // POST /caregiver/safety-reports requires a visitId; the note maps to
    // `description`.
    if (visitId.isEmpty || note.isEmpty) {
      setState(() => _error = 'Visit ID and a description are required');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await ref.read(caregiverApiProvider).reportSafety(
            visitId: visitId,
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
    return AlertDialog(
      backgroundColor: c.surface,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      title: AppText('Report an issue',
          variant: TypeVariant.lead, weight: AppFontWeight.bold),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              label: 'Visit ID',
              hint: 'The related visit',
              controller: _visitId,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: Space.md),
            AppSelectField<IncidentPriority>(
              label: 'Priority',
              value: _priority,
              title: 'Priority',
              icon: LucideIcons.triangleAlert,
              options: _priorityOptions,
              onChanged: (v) => setState(() => _priority = v),
            ),
            const SizedBox(height: Space.md),
            AppTextField(
              label: 'What happened?',
              hint: 'Describe the issue',
              controller: _note,
              keyboardType: TextInputType.multiline,
              errorText: _error,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: AppText('Cancel',
              weight: AppFontWeight.semibold, color: c.textMuted),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: AppText(_busy ? 'Submitting…' : 'Submit',
              weight: AppFontWeight.bold, color: c.brand(700)),
        ),
      ],
    );
  }
}
