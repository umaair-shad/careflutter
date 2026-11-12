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
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/payment.dart';

/// GET /customer/payments — the customer's payments, most recent first.
final customerPaymentsProvider =
    FutureProvider.autoDispose<List<CustomerPaymentWithVisit>>((ref) async {
  final res = await ref.watch(customerApiProvider).listPayments(limit: 50);
  return res.items;
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _serviceLabel(Translate t, String s) => switch (s) {
      'NURSING' => t('p4CustomerB.payments.service.nursing'),
      'PHYSIOTHERAPY' => t('p4CustomerB.payments.service.physiotherapy'),
      'POST_SURGERY_CARE' => t('p4CustomerB.payments.service.postSurgery'),
      'ELDERLY_CARE' => t('p4CustomerB.payments.service.elderly'),
      'DOCTOR' => t('p4CustomerB.payments.service.doctor'),
      _ => s,
    };

String _methodLabel(Translate t, String m) => switch (m) {
      'CASH' => t('p4CustomerB.payments.method.cash'),
      'CARD' => t('p4CustomerB.payments.method.card'),
      'JAZZCASH' => 'JazzCash',
      'EASYPAISA' => 'Easypaisa',
      _ => m,
    };

String _rupees(int paisa) {
  final r = paisa / 100;
  final s = r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(2);
  return 'Rs $s';
}

String _fmtDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final local = d.toLocal();
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}

/// Lists the customer's payments. A pending cash or card payment can be
/// confirmed inline. Ported from RN `PaymentsScreen`.
class PaymentsScreen extends ConsumerWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerPaymentsProvider);
    return AppScreen(
      title: t('p4CustomerB.payments.title'),
      showBack: true,
      scroll: false,
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            5,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 104),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(customerPaymentsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.receipt,
                title: t('p4CustomerB.payments.emptyTitle'),
                text: t('p4CustomerB.payments.emptyText'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(customerPaymentsProvider),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => _PaymentCard(entry: items[i]),
            ),
          );
        },
      ),
    );
  }
}

class _PaymentCard extends ConsumerStatefulWidget {
  const _PaymentCard({required this.entry});
  final CustomerPaymentWithVisit entry;

  @override
  ConsumerState<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends ConsumerState<_PaymentCard> {
  bool _busy = false;

  ({Color bg, Color fg, String label}) _status(
      BuildContext ctx, Translate t, String s) {
    final c = ctx.care;
    switch (s) {
      case 'PAID':
        return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: t('p4CustomerB.payments.status.paid'));
      case 'FAILED':
        return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: t('p4CustomerB.payments.status.failed'));
      case 'REFUNDED':
        return (bg: c.brand(50), fg: c.brand(700), label: t('p4CustomerB.payments.status.refunded'));
      default:
        return (bg: c.accent(50), fg: c.accent(700), label: t('p4CustomerB.payments.status.pending'));
    }
  }

  Future<void> _confirm(bool cash) async {
    final c = context.care;
    final t = ref.read(translateProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText(
            cash
                ? t('p4CustomerB.payments.confirmCashTitle')
                : t('p4CustomerB.payments.confirmTitle'),
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: AppText(
          cash
              ? t('p4CustomerB.payments.confirmCashBody',
                  {'amount': _rupees(widget.entry.payment.amount)})
              : t('p4CustomerB.payments.confirmBody',
                  {'amount': _rupees(widget.entry.payment.amount)}),
          color: c.textMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: AppText(t('p4CustomerB.payments.notYet'),
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: AppText(t('p4CustomerB.payments.confirm'),
                weight: AppFontWeight.bold, color: c.brand(700)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      final api = ref.read(customerApiProvider);
      if (cash) {
        await api.confirmCash(widget.entry.payment.id);
      } else {
        await api.confirmStripe(widget.entry.payment.id);
      }
      if (!mounted) return;
      ref.invalidate(customerPaymentsProvider);
      AppToast.show(context, t('p4CustomerB.payments.confirmed'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final p = widget.entry.payment;
    final st = _status(context, t, p.status);
    final service =
        _serviceLabel(t, widget.entry.visit.booking.booking.serviceType);
    final patient = widget.entry.visit.booking.patient.name;
    final dateIso = p.paidAt ?? p.createdAt;

    final isPending = p.status == 'PENDING';
    final canConfirmCash = isPending && p.method == 'CASH';
    final canConfirmCard = isPending && p.method == 'CARD';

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
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: Icon(LucideIcons.wallet, color: c.brand(700), size: 22),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(service, weight: AppFontWeight.bold, maxLines: 1),
                    const SizedBox(height: 2),
                    AppText(
                      patient.isEmpty
                          ? '${_methodLabel(t, p.method)} · ${_fmtDate(dateIso)}'
                          : '$patient · ${_methodLabel(t, p.method)}',
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppText(_rupees(p.amount),
                      variant: TypeVariant.lead,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700),
                      numeric: true),
                  const SizedBox(height: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: st.bg, borderRadius: BorderRadius.circular(999)),
                    child: AppText(st.label,
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: st.fg),
                  ),
                ],
              ),
            ],
          ),
          if (canConfirmCash || canConfirmCard) ...[
            const SizedBox(height: Space.md),
            Divider(height: 1, color: c.border),
            const SizedBox(height: Space.md),
            AppButton(
              label: canConfirmCash
                  ? t('p4CustomerB.payments.confirmCashBtn')
                  : t('p4CustomerB.payments.confirmBtn'),
              variant: ButtonVariant.success,
              icon: LucideIcons.circleCheck,
              block: true,
              loading: _busy,
              onPressed: _busy ? null : () => _confirm(canConfirmCash),
            ),
          ],
        ],
      ),
    );
  }
}
