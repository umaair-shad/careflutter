import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/pdf_share.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/tinted_icon.dart';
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
  final _searchCtrl = TextEditingController();
  PaymentStatus? _filter;
  String _query = '';
  String _sort = 'newest';
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<PaymentStatus, String>(
      context: context,
      title: t('p4CustomerB.payments.title'),
      showSearch: false,
      showDateRange: true,
      dateRangeLabel: 'Date Range',
      initialStartDate: _startDate,
      initialEndDate: _endDate,
      statusLabel: 'Payment Status',
      statusOptions: [
        FilterOption(PaymentStatus.pending, t('p4CustomerB.payments.status.pending')),
        FilterOption(PaymentStatus.paid, t('p4CustomerB.payments.status.paid')),
        FilterOption(PaymentStatus.failed, t('p4CustomerB.payments.status.failed')),
        FilterOption(PaymentStatus.refunded, t('p4CustomerB.payments.status.refunded')),
      ],
      initialStatus: _filter,
      sortLabel: 'Sort Order',
      sortOptions: const [
        FilterOption('newest', 'Newest first'),
        FilterOption('oldest', 'Oldest first'),
        FilterOption('highest', 'Highest amount'),
        FilterOption('lowest', 'Lowest amount'),
      ],
      initialSort: _sort,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.reset) {
          _filter = null;
          _startDate = null;
          _endDate = null;
          _sort = 'newest';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _filter = res.status;
        _startDate = res.startDate;
        _endDate = res.endDate;
        _sort = res.sort ?? 'newest';
      });
    }
  }

  bool _matches(CustomerPaymentWithVisit e) {
    final p = e.payment;
    if (_filter != null && p.status != _filter!.wire) return false;
    if (_startDate != null) {
      final start = DateTime(_startDate!.year, _startDate!.month, _startDate!.day);
      final created = DateTime.tryParse(p.createdAt);
      if (created != null && created.isBefore(start)) return false;
    }
    if (_endDate != null) {
      final end = DateTime(_endDate!.year, _endDate!.month, _endDate!.day, 23, 59, 59);
      final created = DateTime.tryParse(p.createdAt);
      if (created != null && created.isAfter(end)) return false;
    }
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
    final hasActiveFilters = _filter != null ||
        _query.isNotEmpty ||
        _startDate != null ||
        _endDate != null ||
        _sort != 'newest';

    return AppScreen(
      title: t('p4CustomerB.payments.title'),
      showBack: true,
      trailing: IconButton(
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color:
              hasActiveFilters ? context.care.brand(700) : context.care.text,
        ),
        onPressed: _openFilters,
        tooltip: 'Filter',
      ),
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _searchCtrl,
            hint: t('p4Pay.payments.searchHint'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.md),
          Expanded(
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
          if (_sort == 'oldest') {
            items.sort((a, b) => a.payment.createdAt.compareTo(b.payment.createdAt));
          } else if (_sort == 'highest') {
            items.sort((a, b) => b.payment.amount.compareTo(a.payment.amount));
          } else if (_sort == 'lowest') {
            items.sort((a, b) => a.payment.amount.compareTo(b.payment.amount));
          } else {
            items.sort((a, b) => b.payment.createdAt.compareTo(a.payment.createdAt));
          }

          if (items.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.filter,
                title: t('p4Pay.payments.noMatch'),
                text: t('p4Pay.payments.noMatchText'),
              ),
            );
          }

          return RefreshIndicator(
            color: context.care.brand(700),
            onRefresh: () async =>
                ref.invalidate(customerPaymentsProvider),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: Space.md),
              itemBuilder: (_, i) => Entrance(
                delay: Duration(milliseconds: 35 * (i.clamp(0, 8))),
                child: _PaymentCard(entry: items[i]),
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
    final t = ref.read(translateProvider);
    // A bottom sheet rather than a centred alert; same bool? result.
    final confirmed = await showAppSheet<bool>(
      context: context,
      title: cash
          ? t('p4CustomerB.payments.confirmCashTitle')
          : t('p4CustomerB.payments.confirmTitle'),
      subtitle: cash
          ? t('p4CustomerB.payments.confirmCashBody',
              {'amount': _rupees(widget.entry.payment.amount)})
          : t('p4CustomerB.payments.confirmBody',
              {'amount': _rupees(widget.entry.payment.amount)}),
      body: (_) => const SizedBox.shrink(),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: AppButton(
              label: t('p4CustomerB.payments.notYet'),
              variant: ButtonVariant.secondary,
              onPressed: () => Navigator.of(sheetCtx).pop(false),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppButton(
              label: t('p4CustomerB.payments.confirm'),
              icon: LucideIcons.circleCheck,
              onPressed: () => Navigator.of(sheetCtx).pop(true),
            ),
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

  Future<void> _cancelPendingCard() async {
    final t = ref.read(translateProvider);
    setState(() => _busy = true);
    try {
      await ref
          .read(customerApiProvider)
          .cancelPayment(widget.entry.payment.id);
      if (!mounted) return;
      ref.invalidate(customerPaymentsProvider);
      AppToast.show(context, t('p4Pay.pay.paymentCancelled'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openReceipt() {
    final t = ref.read(translateProvider);
    showAppSheet<void>(
      context: context,
      title: t('p4Pay.payments.receiptTitle'),
      subtitle: _receiptNo(widget.entry.payment),
      body: (_) => _ReceiptSheet(entry: widget.entry),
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
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TintedIcon(
                  icon: LucideIcons.wallet,
                  tone: IconTone.violet,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(service,
                          variant: TypeVariant.body,
                          weight: AppFontWeight.bold,
                          maxLines: 1),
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
                        numeric: true,
                        maxLines: 1),
                    const SizedBox(height: 4),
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
              ],
            ),
            // Compact inline actions instead of full-width 48px buttons.
            if (canConfirmCash || canConfirmCard) ...[
              const SizedBox(height: Space.sm + 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (canConfirmCard) ...[
                    PressScale(
                      onTap: _busy ? null : _cancelPendingCard,
                      child: Container(
                        height: 34,
                        padding:
                            const EdgeInsets.symmetric(horizontal: Space.md),
                        decoration: BoxDecoration(
                          color: c.dangerSoft,
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border:
                              Border.all(color: c.feedback('danger200')),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.x,
                                size: 14, color: c.feedback('danger700')),
                            const SizedBox(width: 4),
                            AppText(
                              t('p4CustomerB.payments.cancelBtn'),
                              variant: TypeVariant.small,
                              weight: AppFontWeight.bold,
                              color: c.feedback('danger700'),
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                  ],
                  PressScale(
                    onTap: _busy ? null : () => _confirm(canConfirmCash),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: Space.md),
                      decoration: BoxDecoration(
                        color: c.feedback('success600'),
                        borderRadius: BorderRadius.circular(Radii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_busy)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          else
                            const Icon(LucideIcons.circleCheck,
                                size: 15, color: Colors.white),
                          const SizedBox(width: 6),
                          AppText(
                            canConfirmCash
                                ? t('p4CustomerB.payments.confirmCashBtn')
                                : t('p4CustomerB.payments.confirmBtn'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: Colors.white,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The body of the receipt-detail sheet (the grab handle, title and receipt
/// number come from [showAppSheet]): the money breakdown (caregiver share,
/// commission), the gateway reference and payout status, plus a PDF download
/// for settled payments.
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
      await sharePdfFile(file, subject: 'Payment Receipt');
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

    final rows = <Widget>[
      _row(c, t('p4Pay.payments.service'), service),
      _row(c, t('p4Pay.payments.method'), _methodLabel(t, p.method)),
      _row(c, t('p4Pay.payments.total'), _rupees(p.amount), strong: true),
      _row(c, t('p4Pay.payments.caregiverShare'), _rupees(p.caregiverAmount)),
      _row(c, t('p4Pay.payments.commission'), _rupees(p.commissionAmount)),
      if ((p.gatewayRef ?? '').isNotEmpty)
        _row(c, t('p4Pay.payments.gatewayRef'), p.gatewayRef!),
      if (p.paidAt != null)
        _row(c, t('p4Pay.payments.paidOn'), _fmtDate(p.paidAt!)),
      if (payout != null)
        _row(c, t('p4Pay.payments.payoutStatus'), payout.status),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
                color: st.bg, borderRadius: BorderRadius.circular(Radii.pill)),
            child: AppText(st.label,
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: st.fg),
          ),
        ),
        const SizedBox(height: Space.md),
        // The breakdown as one bordered surface, hairline-separated.
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                      height: 1,
                      thickness: 1,
                      color: c.border,
                      indent: Space.md,
                      endIndent: Space.md),
                rows[i],
              ],
            ],
          ),
        ),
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
    );
  }

  Widget _row(CareColors c, String label, String value,
          {bool strong = false}) =>
      Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child:
                  AppText(label, variant: TypeVariant.small, color: c.textMuted),
            ),
            const SizedBox(width: Space.md),
            Flexible(
              child: AppText(value,
                  weight:
                      strong ? AppFontWeight.extrabold : AppFontWeight.semibold,
                  color: strong ? c.brand(700) : c.text,
                  align: TextAlign.right,
                  maxLines: 2),
            ),
          ],
        ),
      );
}
