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
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/pdf_share.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/tinted_icon.dart';
import '../data/caregiver_providers.dart';
import '../domain/earnings.dart';
import '../domain/enums.dart';

/// GET /caregiver/earnings — the caregiver's money summary.
final caregiverEarningsProvider =
    FutureProvider.autoDispose<Earnings>((ref) async {
  return ref.watch(caregiverApiProvider).earnings();
});

/// GET /caregiver/payout-accounts — the caregiver's masked payout accounts.
final caregiverPayoutAccountsProvider =
    FutureProvider.autoDispose<List<PayoutAccount>>((ref) async {
  return ref.watch(caregiverApiProvider).payoutAccounts();
});

/// GET /caregiver/payouts — recent payout requests, newest first.
final caregiverPayoutsProvider =
    FutureProvider.autoDispose<List<CaregiverPayoutRequest>>((ref) async {
  final res = await ref.watch(caregiverApiProvider).payouts(limit: 20);
  return res.items;
});

/// Common Pakistani banks for the payout-account bank dropdown. The final
/// `__other__` sentinel reveals a free-text field.
const _kOtherBank = '__other__';
const _pkBanks = <String>[
  'Allied Bank (ABL)',
  'Askari Bank',
  'Bank Al Habib',
  'Bank Alfalah',
  'BankIslami',
  'Bank of Punjab (BOP)',
  'Dubai Islamic Bank',
  'Faysal Bank',
  'Habib Bank (HBL)',
  'Habib Metropolitan Bank',
  'JS Bank',
  'MCB Bank',
  'Meezan Bank',
  'National Bank (NBP)',
  'Soneri Bank',
  'Standard Chartered',
  'Summit Bank',
  'United Bank (UBL)',
];
const _walletProviders = <String>[
  'JazzCash',
];

String _rupees(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'Rs ${r < 0 ? '-' : ''}$buf';
}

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

String _payoutTypeLabel(Translate t, PayoutAccountType type) =>
    type == PayoutAccountType.bank
        ? t('p4CaregiverB.earnings.bankAccount')
        : t('p4CaregiverB.earnings.mobileWallet');

({Color bg, Color fg, String label}) _payoutStatus(
    BuildContext ctx, Translate t, PayoutStatus s) {
  final c = ctx.care;
  switch (s) {
    case PayoutStatus.paid:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success600'),
        label: t('p4CaregiverB.earnings.status.paid')
      );
    case PayoutStatus.transferred:
      return (
        bg: c.feedback('info50'),
        fg: c.feedback('info600'),
        label: t('p4CaregiverB.earnings.status.transferred')
      );
    case PayoutStatus.processing:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4CaregiverB.earnings.status.processing')
      );
    case PayoutStatus.rejected:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger600'),
        label: t('p4CaregiverB.earnings.status.rejected')
      );
    case PayoutStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4CaregiverB.earnings.status.requested')
      );
  }
}

/// Earnings & payouts. A single deep-teal balance hero, four mint summary
/// stats, payout accounts (add/edit/delete) and recent payouts with per-row
/// receipt / confirm actions.
class EarningsScreen extends ConsumerWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverEarningsProvider);
    return AppScreen(
      title: t('p4CaregiverB.earnings.title'),
      showBack: true,
      child: async.when(
        loading: () => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            Skeleton(height: 180, radius: Radii.card),
            SizedBox(height: Space.lg),
            Row(children: [
              Expanded(child: Skeleton(height: 96, radius: Radii.card)),
              SizedBox(width: Space.md),
              Expanded(child: Skeleton(height: 96, radius: Radii.card)),
            ]),
            SizedBox(height: Space.md),
            Row(children: [
              Expanded(child: Skeleton(height: 96, radius: Radii.card)),
              SizedBox(width: Space.md),
              Expanded(child: Skeleton(height: 96, radius: Radii.card)),
            ]),
            SizedBox(height: Space.xl),
            Skeleton(height: 18, width: 150),
            SizedBox(height: Space.md),
            Skeleton(height: 148, radius: Radii.card),
          ],
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(caregiverEarningsProvider),
        ),
        data: (earnings) => _EarningsBody(earnings: earnings),
      ),
    );
  }
}

class _EarningsBody extends ConsumerWidget {
  const _EarningsBody({required this.earnings});
  final Earnings earnings;

  Future<void> _requestPayout(BuildContext context, WidgetRef ref,
      List<PayoutAccount> accounts) async {
    final t = ref.read(translateProvider);
    if (earnings.availableAmount <= 0) {
      AppToast.show(context, t('p4CaregiverB.earnings.nothingAvailable'));
      return;
    }
    if (accounts.isEmpty) {
      AppToast.show(context, t('p4CaregiverB.earnings.addAccountFirst'));
      return;
    }
    final ok = await showAppSheet<bool>(
      context: context,
      title: 'Withdraw earnings instantly',
      body: (_) => _InstantWithdrawSheet(
        account: accounts.first,
        available: earnings.availableAmount,
        owedCommission: earnings.owedCommissionAmount,
        delayMins: earnings.autoReleaseDelayMinutes,
      ),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(caregiverEarningsProvider);
      ref.invalidate(caregiverPayoutsProvider);
      AppToast.show(context, 'Payout sent straight to your account.');
    }
  }

  Future<void> _addAccount(BuildContext context, WidgetRef ref) async {
    final t = ref.read(translateProvider);
    final ok = await showAppSheet<bool>(
      context: context,
      title: t('p4CaregiverB.earnings.addDialog.title'),
      body: (_) => const _AccountDialog(),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(caregiverPayoutAccountsProvider);
      AppToast.show(context, t('p4CaregiverB.earnings.accountAdded'));
    }
  }

  Future<void> _manageAccount(
      BuildContext context, WidgetRef ref, PayoutAccount account) async {
    final t = ref.read(translateProvider);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _AccountActionsSheet(account: account),
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      final ok = await showAppSheet<bool>(
        context: context,
        title: t('p4CgEarn.editTitle'),
        body: (_) => _AccountDialog(account: account),
      );
      if (ok == true && context.mounted) {
        ref.invalidate(caregiverPayoutAccountsProvider);
        AppToast.show(context, t('p4CgEarn.accountUpdated'));
      }
    } else if (action == 'delete') {
      final confirm = await _ConfirmDialog.show(
        context: context,
        title: t('p4CgEarn.deleteAccount'),
        body: t('p4CgEarn.deleteAccountConfirm'),
        confirmLabel: t('p4CgEarn.delete'),
        danger: true,
      );
      if (confirm != true || !context.mounted) return;
      try {
        await ref.read(caregiverApiProvider).deletePayoutAccount(account.id);
        if (!context.mounted) return;
        ref.invalidate(caregiverPayoutAccountsProvider);
        AppToast.show(context, t('p4CgEarn.accountDeleted'));
      } on ApiError catch (e) {
        if (context.mounted) AppToast.show(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final accountsAsync = ref.watch(caregiverPayoutAccountsProvider);
    final accounts = accountsAsync.asData?.value ?? const <PayoutAccount>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The screen's single hero: the one figure that matters — what can be
        // withdrawn right now — with a white pill CTA.
        Entrance(
          child: _BalanceHero(
            earnings: earnings,
            onRequest: () => _requestPayout(context, ref, accounts),
          ),
        ),
        if (earnings.owedCommissionAmount > 0) ...[
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: context.care.accent(50),
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: context.care.accent(200)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TintedIcon(
                  icon: LucideIcons.triangleAlert,
                  tone: IconTone.amber,
                  size: 38,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        'Commission owed from cash visits: ${_rupees(earnings.owedCommissionAmount)}',
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: context.care.accent(800),
                      ),
                      const SizedBox(height: 2),
                      AppText(
                        'From ${earnings.owedCommissionCount} cash visit(s). Automatically deducted when you withdraw online earnings.',
                        variant: TypeVariant.caption,
                        color: context.care.textMuted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        // Four plain facts in one mint language (web parity):
        // Available, Commission owed, Paid out, Platform commission.
        Row(
          children: [
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 60),
                child: _StatCard(
                  icon: LucideIcons.wallet,
                  tone: IconTone.emerald,
                  label: t('p4CgEarn.stat.available'),
                  value: _rupees(earnings.availableAmount),
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 110),
                child: _StatCard(
                  icon: LucideIcons.triangleAlert,
                  tone: IconTone.amber,
                  label: 'Commission owed',
                  value: _rupees(earnings.owedCommissionAmount),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 160),
                child: _StatCard(
                  icon: LucideIcons.trendingUp,
                  tone: IconTone.blue,
                  label: t('p4CgEarn.stat.paidOut'),
                  value: _rupees(earnings.lifetimeEarnings),
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 210),
                child: _StatCard(
                  icon: LucideIcons.percent,
                  tone: IconTone.violet,
                  label: t('p4CgEarn.stat.commission'),
                  value: _rupees(earnings.lifetimeCommission),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),

        // Single active payout account (JazzCash or Bank Account).
        _SectionHead(
          title: 'Payout account',
          action: accounts.isEmpty ? t('p4CaregiverB.earnings.addAccount') : null,
          actionIcon: accounts.isEmpty ? LucideIcons.plus : null,
          onAction: accounts.isEmpty ? () => _addAccount(context, ref) : null,
        ),
        const SizedBox(height: Space.md),
        accountsAsync.when(
          loading: () => const Skeleton(height: 76, radius: Radii.card),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(caregiverPayoutAccountsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return _InfoPanel(
                icon: LucideIcons.landmark,
                tone: IconTone.blue,
                text: 'Add one JazzCash or Bank account to receive instant withdrawals.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ListCard(
                  children: [
                    _AccountRow(
                      t: t,
                      account: items.first,
                      onTap: () => _manageAccount(context, ref, items.first),
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),
                AppText(
                  'Only one payout account can be active at a time. Remove this account first to switch to another.',
                  variant: TypeVariant.caption,
                  color: context.care.textMuted,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.xl),

        // Recent payouts.
        _SectionHead(title: t('p4CaregiverB.earnings.recentPayouts')),
        const SizedBox(height: Space.md),
        ref.watch(caregiverPayoutsProvider).when(
              loading: () => const Skeleton(height: 96, radius: Radii.card),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(caregiverPayoutsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return _InfoPanel(
                    icon: LucideIcons.receipt,
                    tone: IconTone.violet,
                    text: t('p4CaregiverB.earnings.noPayouts'),
                  );
                }
                return _ListCard(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Entrance(
                        delay: Duration(milliseconds: 70 * i),
                        child: _PayoutRow(t: t, entry: items[i]),
                      ),
                  ],
                );
              },
            ),
      ],
    );
  }
}

/// The one deep-teal hero: the available balance and its white pill CTA.
class _BalanceHero extends ConsumerWidget {
  const _BalanceHero({required this.earnings, required this.onRequest});
  final Earnings earnings;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.brand(700),
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: const Icon(LucideIcons.wallet,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppText(
                    t('p4CaregiverB.earnings.availableToWithdraw'),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: Colors.white.withValues(alpha: 0.82),
                    maxLines: 1),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppText(_rupees(earnings.availableAmount),
              variant: TypeVariant.h1,
              weight: AppFontWeight.extrabold,
              color: Colors.white,
              numeric: true,
              maxLines: 1),
          const SizedBox(height: 2),
          AppText(
              t('p4CaregiverB.earnings.paymentsReady',
                  {'count': earnings.availableCount}),
              variant: TypeVariant.caption,
              color: Colors.white.withValues(alpha: 0.78)),
          const SizedBox(height: Space.lg),
          PressScale(
            onTap: onRequest,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg, vertical: Space.sm + 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.wallet,
                      size: 15, color: CareColors.brandFixed(800)),
                  const SizedBox(width: 6),
                  AppText(t('p4CaregiverB.earnings.requestPayout'),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.bold,
                      color: CareColors.brandFixed(800)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A plain surface card: the base for every block on this screen.
class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.padding = const EdgeInsets.all(Space.md),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

/// A bordered container whose rows are hairline-separated.
class _ListCard extends StatelessWidget {
  const _ListCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Bold section title with an optional text link on the right.
class _SectionHead extends StatelessWidget {
  const _SectionHead(
      {required this.title, this.action, this.actionIcon, this.onAction});
  final String title;
  final String? action;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        Expanded(
          child: AppText(title,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              maxLines: 1),
        ),
        if (action != null && onAction != null)
          PressScale(
            onTap: onAction!,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(action!,
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.primaryText),
                const SizedBox(width: 3),
                Icon(actionIcon ?? LucideIcons.arrowRight,
                    size: 16, color: c.primaryText),
              ],
            ),
          ),
      ],
    );
  }
}

/// One money fact: a tinted icon chip, the figure, and its label.
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    this.tone = IconTone.teal,
  });
  final IconData icon;
  final String label;
  final String value;
  final IconTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TintedIcon(icon: icon, tone: tone, size: 36),
          const SizedBox(height: Space.sm + 2),
          AppText(value,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              numeric: true,
              maxLines: 1),
          const SizedBox(height: 1),
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.semibold,
              color: c.textMuted,
              maxLines: 1),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow(
      {required this.t, required this.account, required this.onTap});
  final Translate t;
  final PayoutAccount account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isBank = account.type == PayoutAccountType.bank;
    return PressScale(
      onTap: onTap,
      scale: 0.995,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            TintedIcon(
              icon: isBank ? LucideIcons.landmark : LucideIcons.smartphone,
              tone: isBank ? IconTone.blue : IconTone.violet,
              size: 44,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(account.accountTitle,
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText('${account.provider} · ${account.accountNumber}',
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      numeric: true,
                      maxLines: 1),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            AppText(_payoutTypeLabel(t, account.type),
                variant: TypeVariant.caption, color: c.textMuted),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}

class _PayoutRow extends ConsumerWidget {
  const _PayoutRow({required this.t, required this.entry});
  final Translate t;
  final CaregiverPayoutRequest entry;

  bool get _hasActions {
    final s = entry.request.status;
    return s == PayoutStatus.transferred || s == PayoutStatus.paid;
  }

  Future<void> _openActions(BuildContext context, WidgetRef ref) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _PayoutActionsSheet(entry: entry),
    );
    if (changed == true && context.mounted) {
      ref.invalidate(caregiverEarningsProvider);
      ref.invalidate(caregiverPayoutsProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final r = entry.request;
    final st = _payoutStatus(context, t, r.status);
    return PressScale(
      onTap: _hasActions ? () => _openActions(context, ref) : null,
      scale: 0.995,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(entry.payoutAccount.accountTitle,
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(_fmtDate(r.requestedAt),
                      variant: TypeVariant.small, color: c.textMuted),
                  if (r.issueReportedAt != null) ...[
                    const SizedBox(height: 5),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.triangleAlert,
                            size: 14, color: c.feedback('danger600')),
                        const SizedBox(width: 5),
                        AppText(t('p4CgEarn.issueReported'),
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.bold,
                            color: c.feedback('danger600')),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(_rupees(r.amount),
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.extrabold,
                    numeric: true,
                    maxLines: 1),
                const SizedBox(height: 5),
                _StatusChip(label: st.label, bg: st.bg, fg: st.fg),
                if (_hasActions) ...[
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4CgEarn.manage'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.textMuted),
                      const SizedBox(width: 2),
                      Icon(LucideIcons.chevronRight,
                          size: 14, color: c.textSubtle),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A pill with a soft semantic background and a strong semantic label.
class _StatusChip extends StatelessWidget {
  const _StatusChip(
      {required this.label, required this.bg, required this.fg});
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(label,
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          color: fg),
    );
  }
}

/// A soft tinted panel — where this screen says something rather than shows it.
class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.icon,
    required this.text,
    this.tone = IconTone.blue,
  });
  final IconData icon;
  final String text;
  final IconTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Row(
        children: [
          TintedIcon(icon: icon, tone: tone, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(text,
                variant: TypeVariant.small, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Instant self-service withdrawal sheet (zero admin approval): shows gross
/// available earnings, any owed cash-visit commission deduction, and net amount
/// sent straight to the caregiver's single active JazzCash / Bank account.
class _InstantWithdrawSheet extends ConsumerStatefulWidget {
  const _InstantWithdrawSheet({
    required this.account,
    required this.available,
    required this.owedCommission,
    required this.delayMins,
  });
  final PayoutAccount account;
  final int available;
  final int owedCommission;
  final int delayMins;

  @override
  ConsumerState<_InstantWithdrawSheet> createState() =>
      _InstantWithdrawSheetState();
}

class _InstantWithdrawSheetState extends ConsumerState<_InstantWithdrawSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await ref.read(caregiverApiProvider).withdrawInstant();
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
    final deducted = widget.available < widget.owedCommission
        ? widget.available
        : widget.owedCommission;
    final netSent = widget.available - deducted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            color: c.surfaceMuted,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppText('Available online earnings',
                      variant: TypeVariant.small, color: c.textMuted),
                  AppText(_rupees(widget.available),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.bold,
                      numeric: true),
                ],
              ),
              if (deducted > 0) ...[
                const SizedBox(height: Space.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AppText('Owed cash commission',
                        variant: TypeVariant.small, color: c.accent(800)),
                    AppText('- ${_rupees(deducted)}',
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: c.accent(800),
                        numeric: true),
                  ],
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Divider(height: 1, color: c.border),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppText('Net sent now',
                      variant: TypeVariant.body, weight: AppFontWeight.bold),
                  AppText(_rupees(netSent),
                      variant: TypeVariant.lead,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700),
                      numeric: true),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        AppText(
          'Destination: ${widget.account.provider} ${widget.account.accountNumber} (${widget.account.accountTitle})',
          variant: TypeVariant.small,
          weight: AppFontWeight.semibold,
        ),
        const SizedBox(height: Space.xs),
        AppText(
          'Verified automatically (${widget.delayMins} min after visit completion, no open dispute) and sent straight to your account — zero admin approval wait.',
          variant: TypeVariant.caption,
          color: c.textMuted,
        ),
        if (_error != null) ...[
          const SizedBox(height: Space.sm),
          AppText(_error!,
              variant: TypeVariant.small,
              color: c.feedback('danger600'),
              weight: AppFontWeight.semibold),
        ],
        const SizedBox(height: Space.xl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4CaregiverB.earnings.dialog.cancel'),
                variant: ButtonVariant.secondary,
                onPressed: _busy ? null : () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: netSent > 0
                    ? 'Send ${_rupees(netSent)}'
                    : 'Settle commission',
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

/// A small sheet offering Edit / Delete for a payout account.
class _AccountActionsSheet extends ConsumerWidget {
  const _AccountActionsSheet({required this.account});
  final PayoutAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: Space.md),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: c.borderStrong, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Row(
              children: [
                Expanded(
                  child: AppText(account.accountTitle,
                      variant: TypeVariant.title,
                      weight: AppFontWeight.bold,
                      maxLines: 1),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          ListTile(
            leading: Icon(LucideIcons.pencil, color: c.brand(700)),
            title: AppText(t('p4CgEarn.editAccount'),
                weight: AppFontWeight.semibold),
            onTap: () => Navigator.of(context).pop('edit'),
          ),
          ListTile(
            leading:
                Icon(LucideIcons.trash2, color: c.feedback('danger600')),
            title: AppText(t('p4CgEarn.deleteAccount'),
                weight: AppFontWeight.semibold,
                color: c.feedback('danger700')),
            onTap: () => Navigator.of(context).pop('delete'),
          ),
          const SizedBox(height: Space.md),
        ],
      ),
    );
  }
}

/// A sheet showing a transferred/paid payout's details and its caregiver-side
/// actions: confirm received, report not received, and download the receipt.
class _PayoutActionsSheet extends ConsumerStatefulWidget {
  const _PayoutActionsSheet({required this.entry});
  final CaregiverPayoutRequest entry;

  @override
  ConsumerState<_PayoutActionsSheet> createState() =>
      _PayoutActionsSheetState();
}

class _PayoutActionsSheetState extends ConsumerState<_PayoutActionsSheet> {
  bool _busy = false;

  PayoutRequestRow get _r => widget.entry.request;

  Future<void> _confirm() async {
    final t = ref.read(translateProvider);
    final ok = await _ConfirmDialog.show(
      context: context,
      title: t('p4CgEarn.confirmReceived'),
      body: t('p4CgEarn.confirmReceivedBody'),
      confirmLabel: t('p4CgEarn.confirmReceived'),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(caregiverApiProvider).confirmPayoutReceived(_r.id);
      if (!mounted) return;
      AppToast.show(context, t('p4CgEarn.confirmedToast'));
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.show(context, e.message, error: true);
    }
  }

  Future<void> _report() async {
    final t = ref.read(translateProvider);
    final note = await showAppSheet<String>(
      context: context,
      title: t('p4CgEarn.reportTitle'),
      body: (_) => const _ReportIssueDialog(),
    );
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(caregiverApiProvider).reportPayoutNotReceived(_r.id, note);
      if (!mounted) return;
      AppToast.show(context, t('p4CgEarn.reportedToast'));
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.show(context, e.message, error: true);
    }
  }

  Future<void> _receipt() async {
    final t = ref.read(translateProvider);
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(caregiverApiProvider).payoutReceipt(_r.id);
      final file = File(
          '${Directory.systemTemp.path}/caresaath-payout-${_r.id.substring(0, 8)}.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await sharePdfFile(file, subject: 'Payout Receipt');
      if (!mounted) return;
      setState(() => _busy = false);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.show(context, t('p4CgEarn.couldntOpenReceipt'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final r = _r;
    final st = _payoutStatus(context, t, r.status);
    final isTransferred = r.status == PayoutStatus.transferred;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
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
                  child: AppText(t('p4CgEarn.payoutDetails'),
                      variant: TypeVariant.title, weight: AppFontWeight.bold),
                ),
                _StatusChip(label: st.label, bg: st.bg, fg: st.fg),
              ],
            ),
            const SizedBox(height: Space.lg),
            AppText(_rupees(r.amount),
                variant: TypeVariant.h1,
                weight: AppFontWeight.extrabold,
                color: c.brand(700),
                numeric: true),
            const SizedBox(height: Space.md),
            _DetailRow(
                label: t('p4CgEarn.toAccount'),
                value:
                    '${widget.entry.payoutAccount.accountTitle} · ${widget.entry.payoutAccount.accountNumber}'),
            _DetailRow(
                label: t('p4CgEarn.requestedOn'),
                value: _fmtDate(r.requestedAt)),
            if (r.transferredAt != null)
              _DetailRow(
                  label: t('p4CgEarn.transferredOn'),
                  value: _fmtDate(r.transferredAt!)),
            if (r.transferReference != null && r.transferReference!.isNotEmpty)
              _DetailRow(
                  label: t('p4CgEarn.reference'),
                  value: r.transferReference!),
            if (r.issueReportedAt != null && r.issueNote != null)
              _DetailRow(
                  label: t('p4CgEarn.issueReported'), value: r.issueNote!),
            const SizedBox(height: Space.lg),
            AppButton(
              label: t('p4CgEarn.viewReceipt'),
              variant: ButtonVariant.secondary,
              icon: LucideIcons.fileText,
              block: true,
              loading: _busy,
              onPressed: _busy ? null : _receipt,
            ),
            if (isTransferred) ...[
              const SizedBox(height: Space.md),
              AppButton(
                label: t('p4CgEarn.confirmReceived'),
                variant: ButtonVariant.success,
                icon: LucideIcons.check,
                block: true,
                onPressed: _busy ? null : _confirm,
              ),
              const SizedBox(height: Space.md),
              AppButton(
                label: t('p4CgEarn.reportNotReceived'),
                variant: ButtonVariant.dangerOutline,
                icon: LucideIcons.triangleAlert,
                block: true,
                onPressed: _busy ? null : _report,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: AppText(label,
                variant: TypeVariant.small, color: c.textMuted),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(value,
                variant: TypeVariant.small, weight: AppFontWeight.semibold),
          ),
        ],
      ),
    );
  }
}

/// A generic confirm/cancel bottom sheet.
class _ConfirmDialog extends ConsumerWidget {
  const _ConfirmDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
    this.danger = false,
  });
  final String title;
  final String body;
  final String confirmLabel;
  final bool danger;

  static Future<bool?> show({
    required BuildContext context,
    required String title,
    required String body,
    required String confirmLabel,
    bool danger = false,
  }) {
    return showAppSheet<bool>(
      context: context,
      title: title,
      body: (_) => _ConfirmDialog(
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        danger: danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppText(body, color: c.textMuted),
        const SizedBox(height: Space.xl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4CaregiverB.earnings.dialog.cancel'),
                variant: ButtonVariant.secondary,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: confirmLabel,
                variant: danger ? ButtonVariant.danger : ButtonVariant.primary,
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Collects a note for the "payout not received" report as a bottom sheet.
class _ReportIssueDialog extends ConsumerStatefulWidget {
  const _ReportIssueDialog();

  @override
  ConsumerState<_ReportIssueDialog> createState() => _ReportIssueDialogState();
}

class _ReportIssueDialogState extends ConsumerState<_ReportIssueDialog> {
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final note = _note.text.trim();
    if (note.isEmpty) {
      setState(() =>
          _error = ref.read(translateProvider)('p4CgEarn.reportNoteRequired'));
      return;
    }
    Navigator.of(context).pop(note);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppText(t('p4CgEarn.reportBody'), color: c.textMuted),
        const SizedBox(height: Space.md),
        AppTextField(
          hint: t('p4CgEarn.reportHint'),
          controller: _note,
          keyboardType: TextInputType.multiline,
          errorText: _error,
        ),
        const SizedBox(height: Space.xl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4CaregiverB.earnings.dialog.cancel'),
                variant: ButtonVariant.secondary,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: t('p4CgEarn.send'),
                variant: ButtonVariant.danger,
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Adds or edits a payout account (bank or mobile wallet). Bank/wallet provider
/// is a dropdown of common options (with an "Other" free-text escape), and the
/// account number is validated as an IBAN / account number or a mobile number.
class _AccountDialog extends ConsumerStatefulWidget {
  const _AccountDialog({this.account});
  final PayoutAccount? account;

  @override
  ConsumerState<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends ConsumerState<_AccountDialog> {
  late PayoutAccountType _type;
  late String _provider; // selected dropdown value or _kOtherBank
  final _customProvider = TextEditingController();
  final _title = TextEditingController();
  final _number = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _numberError;

  bool get _isEdit => widget.account != null;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    _type = a?.type ?? PayoutAccountType.bank;
    _title.text = a?.accountTitle ?? '';
    if (a != null) {
      final known = _optionsFor(_type).contains(a.provider);
      if (known) {
        _provider = a.provider;
      } else {
        _provider = _kOtherBank;
        _customProvider.text = a.provider;
      }
    } else {
      _provider = _optionsFor(_type).first;
    }
  }

  List<String> _optionsFor(PayoutAccountType type) =>
      type == PayoutAccountType.bank ? _pkBanks : _walletProviders;

  @override
  void dispose() {
    _customProvider.dispose();
    _title.dispose();
    _number.dispose();
    super.dispose();
  }

  void _onTypeChanged(PayoutAccountType v) {
    setState(() {
      _type = v;
      _provider = _optionsFor(v).first;
      _customProvider.clear();
      _numberError = null;
    });
  }

  /// Validates the account number for the current type. Returns an error key or
  /// null when valid.
  String? _validateNumber(String raw) {
    final v = raw.replaceAll(RegExp(r'[\s-]'), '');
    if (_type == PayoutAccountType.bank) {
      final upper = v.toUpperCase();
      if (upper.startsWith('PK')) {
        // Pakistani IBAN: PK + 2 check digits + 4 bank letters + 16 digits.
        if (!RegExp(r'^PK\d{2}[A-Z]{4}\d{16}$').hasMatch(upper)) {
          return 'p4CgEarn.ibanInvalid';
        }
        return null;
      }
      // A plain account number: 8–20 digits.
      if (!RegExp(r'^\d{8,20}$').hasMatch(v)) return 'p4CgEarn.accountNumberInvalid';
      return null;
    }
    // Mobile wallet: Pakistani mobile number 03XXXXXXXXX (allow 92/+92 prefix).
    final normalized = v.replaceFirst(RegExp(r'^\+?92'), '0');
    if (!RegExp(r'^03\d{9}$').hasMatch(normalized)) return 'p4CgEarn.mobileInvalid';
    return null;
  }

  Future<void> _submit() async {
    final t = ref.read(translateProvider);
    final provider = _provider == _kOtherBank
        ? _customProvider.text.trim()
        : _provider;
    final title = _title.text.trim();
    final number = _number.text.trim();

    if (provider.isEmpty || title.isEmpty) {
      setState(() => _error =
          t('p4CaregiverB.earnings.addDialog.fillEveryField'));
      return;
    }
    // On edit, a blank number means "keep the existing one".
    final changingNumber = !_isEdit || number.isNotEmpty;
    if (!_isEdit && number.isEmpty) {
      setState(() => _error =
          t('p4CaregiverB.earnings.addDialog.fillEveryField'));
      return;
    }
    if (changingNumber) {
      final err = _validateNumber(number);
      if (err != null) {
        setState(() {
          _error = null;
          _numberError = t(err);
        });
        return;
      }
    }
    setState(() {
      _error = null;
      _numberError = null;
      _busy = true;
    });
    try {
      final api = ref.read(caregiverApiProvider);
      if (_isEdit) {
        await api.updatePayoutAccount(
          widget.account!.id,
          UpdatePayoutAccountInput(
            type: _type,
            provider: provider,
            accountTitle: title,
            accountNumber: changingNumber ? number : null,
          ),
        );
      } else {
        await api.createPayoutAccount(
          PayoutAccountInput(
            type: _type,
            provider: provider,
            accountTitle: title,
            accountNumber: number,
          ),
        );
      }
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
    final t = ref.watch(translateProvider);
    final isBank = _type == PayoutAccountType.bank;
    final isOther = _provider == _kOtherBank;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
            Segmented<PayoutAccountType>(
              value: _type,
              onChanged: _onTypeChanged,
              options: [
                SegmentOption(PayoutAccountType.bank,
                    t('p4CaregiverB.earnings.addDialog.bank')),
                SegmentOption(PayoutAccountType.mobileWallet,
                    t('p4CaregiverB.earnings.addDialog.wallet')),
              ],
            ),
            const SizedBox(height: Space.lg),
            AppSelectField<String>(
              label: isBank
                  ? t('p4CaregiverB.earnings.addDialog.bankName')
                  : t('p4CaregiverB.earnings.addDialog.walletProvider'),
              value: _provider,
              title: isBank
                  ? t('p4CgEarn.selectBank')
                  : t('p4CgEarn.selectWallet'),
              options: [
                for (final o in _optionsFor(_type)) (value: o, label: o),
                (value: _kOtherBank, label: t('p4CgEarn.other')),
              ],
              onChanged: (v) => setState(() => _provider = v),
            ),
            if (isOther) ...[
              const SizedBox(height: Space.md),
              AppTextField(
                label: t('p4CgEarn.customProvider'),
                hint: isBank
                    ? t('p4CaregiverB.earnings.addDialog.bankNameHint')
                    : t('p4CaregiverB.earnings.addDialog.walletProviderHint'),
                controller: _customProvider,
                textInputAction: TextInputAction.next,
              ),
            ],
            const SizedBox(height: Space.md),
            AppTextField(
              label: t('p4CaregiverB.earnings.addDialog.accountTitle'),
              hint: t('p4CaregiverB.earnings.addDialog.accountTitleHint'),
              controller: _title,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: Space.md),
            AppTextField(
              label: isBank
                  ? t('p4CaregiverB.earnings.addDialog.bankNumber')
                  : t('p4CaregiverB.earnings.addDialog.mobileNumber'),
              hint: _isEdit
                  ? t('p4CgEarn.leaveBlankToKeep')
                  : (isBank
                      ? t('p4CaregiverB.earnings.addDialog.bankNumberHint')
                      : t('p4CaregiverB.earnings.addDialog.mobileNumberHint')),
              controller: _number,
              keyboardType: isBank
                  ? TextInputType.text
                  : TextInputType.phone,
              textInputAction: TextInputAction.done,
              errorText: _numberError ?? _error,
              onChanged: (_) {
                if (_numberError != null || _error != null) {
                  setState(() {
                    _numberError = null;
                    _error = null;
                  });
                }
              },
            ),
            const SizedBox(height: Space.xl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4CaregiverB.earnings.addDialog.cancel'),
                variant: ButtonVariant.secondary,
                onPressed: _busy ? null : () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: _busy
                    ? t('p4CaregiverB.earnings.addDialog.saving')
                    : (_isEdit
                        ? t('p4CgEarn.save')
                        : t('p4CaregiverB.earnings.addDialog.add')),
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
