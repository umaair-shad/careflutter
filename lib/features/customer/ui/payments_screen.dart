import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/customer_enums.dart';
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

/// The receipt number the backend prints on the PDF (`CS-<year>-<id8>`).
String _receiptNo(CustomerPayment p) {
  final year = (DateTime.tryParse(p.paidAt ?? p.createdAt) ?? DateTime.now())
      .toUtc()
      .year;
  final id = p.id.length >= 8 ? p.id.substring(0, 8) : p.id;
  return 'CS-$year-${id.toUpperCase()}';
}

/// Lists the customer's payments with a status filter and search. A pending cash
/// or card payment can be confirmed inline; tapping a row opens the receipt
/// detail (with a PDF download for settled payments). Ported from RN
/// `PaymentsScreen`, extended to web parity.
class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  PaymentStatus? _filter;
  String _query = '';

  bool _matches(CustomerPaymentWithVisit e) {
    final p = e.payment;
    if (_filter != null && p.status != _filter!.wire) return false;
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final service = e.visit.booking.booking.serviceType.toLowerCase();
    final patient = e.visit.booking.patient.name.toLowerCase();
    final method = p.method.toLowerCase();
    return service.contains(q) ||
        patient.contains(q) ||
        method.contains(q) ||
        _receiptNo(p).toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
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
        data: (all) {
          if (all.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.receipt,
                title: t('p4CustomerB.payments.emptyTitle'),
                text: t('p4CustomerB.payments.emptyText'),
              ),
            );
          }
          final items = all.where(_matches).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                hint: t('p4Pay.payments.searchHint'),
                prefix: Icon(LucideIcons.search,
                    size: 18, color: context.care.textMuted),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: Space.md),
              _FilterChips(
                t: t,
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
              ),
              const SizedBox(height: Space.md),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: EmptyView(
                          icon: LucideIcons.filter,
                          title: t('p4Pay.payments.noMatch'),
                          text: t('p4Pay.payments.noMatchText'),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async =>
                            ref.invalidate(customerPaymentsProvider),
                        child: ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: Space.md),
                          itemBuilder: (_, i) => _PaymentCard(entry: items[i]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips(
      {required this.t, required this.value, required this.onChanged});
  final Translate t;
  final PaymentStatus? value;
  final ValueChanged<PaymentStatus?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final opts = <({PaymentStatus? value, String label})>[
      (value: null, label: t('p4Pay.payments.filterAll')),
      (value: PaymentStatus.pending, label: t('p4CustomerB.payments.status.pending')),
      (value: PaymentStatus.paid, label: t('p4CustomerB.payments.status.paid')),
      (value: PaymentStatus.failed, label: t('p4CustomerB.payments.status.failed')),
      (value: PaymentStatus.refunded, label: t('p4CustomerB.payments.status.refunded')),
    ];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: opts.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
        itemBuilder: (_, i) {
          final o = opts[i];
          final on = o.value == value;
          return GestureDetector(
            onTap: () => onChanged(o.value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding:
                  const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 8),
              decoration: BoxDecoration(
                color: on ? c.brand(700) : c.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? c.brand(700) : c.border),
              ),
              child: AppText(o.label,
                  variant: TypeVariant.small,
                  weight: AppFontWeight.semibold,
                  color: on ? Colors.white : c.text),
            ),
          );
        },
      ),
    );
  }
}

({Color bg, Color fg, String label}) _statusChip(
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

class _PaymentCard extends ConsumerStatefulWidget {
  const _PaymentCard({required this.entry});
  final CustomerPaymentWithVisit entry;

  @override
  ConsumerState<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends ConsumerState<_PaymentCard> {
  bool _busy = false;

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

  void _openReceipt() {
    final c = context.care;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _ReceiptSheet(entry: widget.entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final p = widget.entry.payment;
    final st = _statusChip(context, t, p.status);
    final service =
        _serviceLabel(t, widget.entry.visit.booking.booking.serviceType);
    final patient = widget.entry.visit.booking.patient.name;
    final dateIso = p.paidAt ?? p.createdAt;

    final isPending = p.status == 'PENDING';
    final canConfirmCash = isPending && p.method == 'CASH';
    final canConfirmCard = isPending && p.method == 'CARD';

    return GestureDetector(
      onTap: _openReceipt,
      behavior: HitTestBehavior.opaque,
      child: Container(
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
      ),
    );
  }
}

/// The receipt-detail sheet: the money breakdown (caregiver share, commission),
/// the gateway reference, the receipt number and payout status, plus a PDF
/// download for settled payments.
class _ReceiptSheet extends ConsumerStatefulWidget {
  const _ReceiptSheet({required this.entry});
  final CustomerPaymentWithVisit entry;

  @override
  ConsumerState<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends ConsumerState<_ReceiptSheet> {
  bool _downloading = false;

  Future<void> _download() async {
    final t = ref.read(translateProvider);
    final p = widget.entry.payment;
    setState(() => _downloading = true);
    try {
      final bytes = await ref.read(customerApiProvider).paymentReceipt(p.id);
      final id = p.id.length >= 8 ? p.id.substring(0, 8) : p.id;
      final file =
          File('${Directory.systemTemp.path}/care-sath-receipt-$id.pdf');
      await file.writeAsBytes(bytes, flush: true);
      final ok = await launchUrl(Uri.file(file.path),
          mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        AppToast.show(context, t('p4Pay.payments.downloadError'), error: true);
      }
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('p4Pay.payments.downloadError'), error: true);
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final p = widget.entry.payment;
    final st = _statusChip(context, t, p.status);
    final service =
        _serviceLabel(t, widget.entry.visit.booking.booking.serviceType);
    final payout = widget.entry.payoutRequest;

    return SafeArea(
      child: Padding(
        padding:
            const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4Pay.payments.receiptTitle'),
                          variant: TypeVariant.title,
                          weight: AppFontWeight.bold),
                      AppText(_receiptNo(p),
                          variant: TypeVariant.small, color: c.textMuted),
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
            const SizedBox(height: Space.lg),
            _row(c, t('p4Pay.payments.service'), service),
            _row(c, t('p4Pay.payments.method'), _methodLabel(t, p.method)),
            _row(c, t('p4Pay.payments.total'), _rupees(p.amount), strong: true),
            _row(c, t('p4Pay.payments.caregiverShare'),
                _rupees(p.caregiverAmount)),
            _row(c, t('p4Pay.payments.commission'),
                _rupees(p.commissionAmount)),
            if ((p.gatewayRef ?? '').isNotEmpty)
              _row(c, t('p4Pay.payments.gatewayRef'), p.gatewayRef!),
            if (p.paidAt != null)
              _row(c, t('p4Pay.payments.paidOn'), _fmtDate(p.paidAt!)),
            if (payout != null)
              _row(c, t('p4Pay.payments.payoutStatus'), payout.status),
            if (p.status == 'PAID') ...[
              const SizedBox(height: Space.lg),
              AppButton(
                label: t('p4Pay.payments.downloadPdf'),
                icon: LucideIcons.download,
                block: true,
                loading: _downloading,
                onPressed: _downloading ? null : _download,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(dynamic c, String label, String value, {bool strong = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppText(label,
                  variant: TypeVariant.small, color: c.textMuted),
            ),
            const SizedBox(width: Space.md),
            Flexible(
              child: AppText(value,
                  weight: strong ? AppFontWeight.extrabold : AppFontWeight.semibold,
                  color: strong ? c.brand(700) : c.text,
                  align: TextAlign.right,
                  maxLines: 2),
            ),
          ],
        ),
      );
}
