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
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import '../domain/dispute.dart';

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

String _serviceLabel(Translate t, String s) => switch (s) {
      'NURSING' => t('p4Misc.disputes.service.nursing'),
      'PHYSIOTHERAPY' => t('p4Misc.disputes.service.physiotherapy'),
      'POST_SURGERY_CARE' => t('p4Misc.disputes.service.postSurgery'),
      'ELDERLY_CARE' => t('p4Misc.disputes.service.elderly'),
      'DOCTOR' => t('p4Misc.disputes.service.doctor'),
      _ => s,
    };

({Color bg, Color fg, String label}) _statusChip(
    BuildContext ctx, Translate t, String s) {
  final c = ctx.care;
  switch (s) {
    case 'RESOLVED':
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Misc.disputes.statusResolved')
      );
    default:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Misc.disputes.statusOpen')
      );
  }
}

/// GET /disputes — the customer's raised disputes, with a "raise a dispute" flow
/// that collects a past visit plus a description.
class DisputesScreen extends ConsumerWidget {
  const DisputesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerDisputesProvider);
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4Misc.disputes.title'),
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      child: async.when(
        loading: () => const _ListSkeleton(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(customerDisputesProvider),
        ),
        data: (disputes) => _content(context, ref, disputes),
      ),
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, List<DisputeRow> items) {
    final t = ref.watch(translateProvider);
    Future<void> refresh() async {
      ref.invalidate(customerDisputesProvider);
      await ref.read(customerDisputesProvider.future).catchError((_) => <DisputeRow>[]);
    }

    if (items.isEmpty) {
      return RefreshIndicator(
        color: context.care.brand(700),
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            const SizedBox(height: Space.xxl),
            EmptyView(
              icon: LucideIcons.gavel,
              title: t('p4Misc.disputes.emptyTitle'),
              text: t('p4Misc.disputes.emptyText'),
              action: AppButton(
                label: t('p4Misc.disputes.raise'),
                icon: LucideIcons.plus,
                onPressed: () => _openRaiseSheet(context, ref),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: context.care.brand(700),
            onRefresh: refresh,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                  Space.lg, Space.lg, Space.lg, Space.xxl),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => _DisputeCard(dispute: items[i]),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.lg, Space.sm, Space.lg, Space.md),
            child: AppButton(
              label: t('p4Misc.disputes.raise'),
              icon: LucideIcons.plus,
              block: true,
              onPressed: () => _openRaiseSheet(context, ref),
            ),
          ),
        ),
      ],
    );
  }

  void _openRaiseSheet(BuildContext context, WidgetRef ref) {
    final c = context.care;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => const _RaiseDisputeSheet(),
    );
  }
}

class _DisputeCard extends ConsumerWidget {
  const _DisputeCard({required this.dispute});
  final DisputeRow dispute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final st = _statusChip(context, t, dispute.status);
    final visitRef = dispute.visitId.isEmpty
        ? t('p4Misc.disputes.visit')
        : t('p4Misc.disputes.visitRef', {
            'id': dispute.visitId
                .substring(0, dispute.visitId.length.clamp(0, 8))
          });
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
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: Icon(LucideIcons.gavel, color: c.brand(700), size: 20),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(visitRef, weight: AppFontWeight.bold, maxLines: 1),
                    const SizedBox(height: 2),
                    AppText(_fmtDate(dispute.createdAt),
                        variant: TypeVariant.caption, color: c.textMuted),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
          AppText(dispute.description, color: c.text, maxLines: 4),
          if ((dispute.resolutionNote ?? '').isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.feedback('success50'),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(t('p4Misc.disputes.resolution'),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.feedback('success700')),
                  const SizedBox(height: 2),
                  AppText(dispute.resolutionNote!,
                      variant: TypeVariant.small,
                      color: c.feedback('success700')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A bottom sheet that collects the required fields of `raiseDispute`: a visit
/// (picked from the customer's past bookings) and a description.
class _RaiseDisputeSheet extends ConsumerStatefulWidget {
  const _RaiseDisputeSheet();

  @override
  ConsumerState<_RaiseDisputeSheet> createState() => _RaiseDisputeSheetState();
}

class _RaiseDisputeSheetState extends ConsumerState<_RaiseDisputeSheet> {
  final _description = TextEditingController();
  String? _visitId;
  bool _submitted = false;
  bool _saving = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String? get _visitError =>
      _visitId == null ? ref.read(translateProvider)('p4Misc.disputes.selectVisit') : null;
  String? get _descError => _description.text.trim().length < 10
      ? ref.read(translateProvider)('p4Misc.disputes.errDesc')
      : null;

  Future<void> _submit(List<({String id, String label})> visits) async {
    setState(() => _submitted = true);
    if (_visitError != null || _descError != null) return;
    setState(() => _saving = true);
    try {
      await ref.read(customerApiProvider).raiseDispute(
            visitId: _visitId!,
            description: _description.text.trim(),
          );
      if (!mounted) return;
      ref.invalidate(customerDisputesProvider);
      Navigator.of(context).pop();
      AppToast.show(context, ref.read(translateProvider)('p4Misc.disputes.submitted'));
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final bookings = ref.watch(customerBookingsProvider);
    final insets = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              Space.lg, Space.md, Space.lg, Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: c.borderStrong,
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: Space.lg),
              AppText(t('p4Misc.disputes.raise'),
                  variant: TypeVariant.title, weight: AppFontWeight.bold),
              const SizedBox(height: Space.xs),
              AppText(
                t('p4Misc.disputes.sheetSubtitle'),
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
              const SizedBox(height: Space.lg),
              bookings.when(
                loading: () => const Skeleton(height: 52),
                error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(customerBookingsProvider),
                ),
                data: (list) {
                  final visits = _visitOptions(list);
                  if (visits.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(Space.lg),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(color: c.border),
                      ),
                      child: AppText(
                        t('p4Misc.disputes.noVisits'),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSelectField<String>(
                        label: t('p4Misc.disputes.visit'),
                        title: t('p4Misc.disputes.selectVisit'),
                        placeholder: t('p4Misc.disputes.chooseVisit'),
                        icon: LucideIcons.calendar,
                        value: _visitId,
                        errorText: _submitted ? _visitError : null,
                        options: [
                          for (final v in visits) (value: v.id, label: v.label),
                        ],
                        onChanged: (v) => setState(() => _visitId = v),
                      ),
                      const SizedBox(height: Space.lg),
                      AppTextField(
                        label: t('p4Misc.disputes.whatWrong'),
                        hint: t('p4Misc.disputes.descHint'),
                        controller: _description,
                        keyboardType: TextInputType.multiline,
                        errorText: _submitted ? _descError : null,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: Space.xl),
                      AppButton(
                        label: t('p4Misc.disputes.submit'),
                        icon: LucideIcons.send,
                        block: true,
                        loading: _saving,
                        onPressed: _saving ? null : () => _submit(visits),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<({String id, String label})> _visitOptions(
      List<CustomerBookingListItem> bookings) {
    final t = ref.read(translateProvider);
    final out = <({String id, String label})>[];
    for (final b in bookings) {
      final service = _serviceLabel(t, b.booking.serviceType);
      for (final v in b.visits) {
        out.add((
          id: v.id,
          label: '$service · ${_fmtDate(v.scheduledDate)}',
        ));
      }
    }
    return out;
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: const [
        Skeleton(height: 120),
        SizedBox(height: Space.md),
        Skeleton(height: 120),
        SizedBox(height: Space.md),
        Skeleton(height: 120),
      ],
    );
  }
}
