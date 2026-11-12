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
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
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

String _rupees(int paisa) {
  final r = paisa / 100;
  final s = r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(2);
  return 'Rs $s';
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
        fg: c.feedback('success700'),
        label: t('p4CaregiverB.earnings.status.paid')
      );
    case PayoutStatus.transferred:
      return (
        bg: c.feedback('info50'),
        fg: c.feedback('info700'),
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
        fg: c.feedback('danger700'),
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

/// A deep teal hero gradient, contrast-safe for white text in both themes.
LinearGradient _heroGradient(CareColors c) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [c.brand(700), c.brand(900)],
    );

/// Earnings & payouts. Summary cards, payout accounts, a request-payout action,
/// and recent payouts. Matches the customer `PaymentsScreen` look and feel.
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
            Skeleton(height: 148),
            SizedBox(height: Space.md),
            Skeleton(height: 84),
            SizedBox(height: Space.lg),
            Skeleton(height: 120),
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _RequestPayoutDialog(
        accounts: accounts,
        amount: earnings.availableAmount,
      ),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(caregiverEarningsProvider);
      ref.invalidate(caregiverPayoutsProvider);
      AppToast.show(context, t('p4CaregiverB.earnings.payoutRequested'));
    }
  }

  Future<void> _addAccount(BuildContext context, WidgetRef ref) async {
    final t = ref.read(translateProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddAccountDialog(),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(caregiverPayoutAccountsProvider);
      AppToast.show(context, t('p4CaregiverB.earnings.accountAdded'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final accountsAsync = ref.watch(caregiverPayoutAccountsProvider);
    final accounts = accountsAsync.asData?.value ?? const <PayoutAccount>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Available-to-withdraw hero.
        Entrance(
          child: PremiumCard(
            gradient: _heroGradient(c),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: const Icon(LucideIcons.wallet,
                          color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: AppText(
                          t('p4CaregiverB.earnings.availableToWithdraw'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.semibold,
                          color: CareColors.brandFixed(100),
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
                    color: CareColors.brandFixed(100)),
                const SizedBox(height: Space.lg),
                AppButton(
                  label: t('p4CaregiverB.earnings.requestPayout'),
                  variant: ButtonVariant.secondary,
                  icon: LucideIcons.wallet,
                  block: true,
                  onPressed: () => _requestPayout(context, ref, accounts),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        // Secondary stat cards.
        Row(
          children: [
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 70),
                child: StatTile(
                  icon: LucideIcons.trendingUp,
                  tint: c.feedback('success600'),
                  label: t('p4CaregiverB.earnings.totalEarned'),
                  value: _rupees(earnings.lifetimeEarnings),
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 140),
                child: StatTile(
                  icon: LucideIcons.clock,
                  tint: c.accent(500),
                  label: t('p4CaregiverB.earnings.pending'),
                  value: _rupees(earnings.pendingAmount),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),

        // Payout accounts.
        SectionHeader(
          title: t('p4CaregiverB.earnings.payoutAccounts'),
          action: _TextAction(
            label: t('p4CaregiverB.earnings.addAccount'),
            icon: LucideIcons.plus,
            onTap: () => _addAccount(context, ref),
          ),
        ),
        accountsAsync.when(
          loading: () => const Skeleton(height: 72),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(caregiverPayoutAccountsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return _InfoCard(
                icon: LucideIcons.landmark,
                text: t('p4CaregiverB.earnings.noAccounts'),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.md),
                  Entrance(
                    delay: Duration(milliseconds: 70 * i),
                    child: _AccountCard(t: t, account: items[i]),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: Space.xl),

        // Recent payouts.
        SectionHeader(title: t('p4CaregiverB.earnings.recentPayouts')),
        ref.watch(caregiverPayoutsProvider).when(
              loading: () => const Skeleton(height: 92),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(caregiverPayoutsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return _InfoCard(
                    icon: LucideIcons.receipt,
                    text: t('p4CaregiverB.earnings.noPayouts'),
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: Space.md),
                      Entrance(
                        delay: Duration(milliseconds: 70 * i),
                        child: _PayoutCard(t: t, entry: items[i]),
                      ),
                    ],
                  ],
                );
              },
            ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.t, required this.account});
  final Translate t;
  final PayoutAccount account;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isBank = account.type == PayoutAccountType.bank;
    return PremiumCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md)),
            child: Icon(
                isBank
                    ? LucideIcons.landmark
                    : LucideIcons.smartphone,
                color: c.brand(700),
                size: 22),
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
        ],
      ),
    );
  }
}

class _PayoutCard extends StatelessWidget {
  const _PayoutCard({required this.t, required this.entry});
  final Translate t;
  final CaregiverPayoutRequest entry;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final r = entry.request;
    final st = _payoutStatus(context, t, r.status);
    return PremiumCard(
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
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppText(_rupees(r.amount),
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
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.feedback('info600').withValues(alpha: c.isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, size: 19, color: c.feedback('info600')),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(text, variant: TypeVariant.small, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction(
      {required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: c.brand(700)),
            const SizedBox(width: 4),
            AppText(label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.brand(700)),
          ],
        ),
      ),
    );
  }
}

/// Confirms a payout request of [amount] to a chosen account.
class _RequestPayoutDialog extends ConsumerStatefulWidget {
  const _RequestPayoutDialog({required this.accounts, required this.amount});
  final List<PayoutAccount> accounts;
  final int amount;

  @override
  ConsumerState<_RequestPayoutDialog> createState() =>
      _RequestPayoutDialogState();
}

class _RequestPayoutDialogState extends ConsumerState<_RequestPayoutDialog> {
  late String _accountId = widget.accounts.first.id;
  bool _busy = false;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ref.read(caregiverApiProvider).requestPayout(
            payoutAccountId: _accountId,
            amount: widget.amount,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return AlertDialog(
      backgroundColor: c.surface,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      title: AppText(t('p4CaregiverB.earnings.dialog.requestTitle'),
          variant: TypeVariant.lead, weight: AppFontWeight.bold),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppText(
              t('p4CaregiverB.earnings.dialog.withdrawTo',
                  {'amount': _rupees(widget.amount)}),
              color: c.textMuted),
          const SizedBox(height: Space.lg),
          AppSelectField<String>(
            label: t('p4CaregiverB.earnings.dialog.payoutAccount'),
            value: _accountId,
            title: t('p4CaregiverB.earnings.dialog.chooseAccount'),
            options: [
              for (final a in widget.accounts)
                (value: a.id, label: '${a.accountTitle} · ${a.accountNumber}'),
            ],
            onChanged: (v) => setState(() => _accountId = v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: AppText(t('p4CaregiverB.earnings.dialog.cancel'),
              weight: AppFontWeight.semibold, color: c.textMuted),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: AppText(
              _busy
                  ? t('p4CaregiverB.earnings.dialog.requesting')
                  : t('p4CaregiverB.earnings.dialog.confirm'),
              weight: AppFontWeight.bold, color: c.brand(700)),
        ),
      ],
    );
  }
}

/// Collects a new payout account (bank or mobile wallet).
class _AddAccountDialog extends ConsumerStatefulWidget {
  const _AddAccountDialog();

  @override
  ConsumerState<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends ConsumerState<_AddAccountDialog> {
  PayoutAccountType _type = PayoutAccountType.bank;
  final _provider = TextEditingController();
  final _title = TextEditingController();
  final _number = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _provider.dispose();
    _title.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final provider = _provider.text.trim();
    final title = _title.text.trim();
    final number = _number.text.trim();
    if (provider.isEmpty || title.isEmpty || number.isEmpty) {
      setState(() => _error = ref
          .read(translateProvider)('p4CaregiverB.earnings.addDialog.fillEveryField'));
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await ref.read(caregiverApiProvider).createPayoutAccount(
            PayoutAccountInput(
              type: _type,
              provider: provider,
              accountTitle: title,
              accountNumber: number,
            ),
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
    final isBank = _type == PayoutAccountType.bank;
    return AlertDialog(
      backgroundColor: c.surface,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      title: AppText(t('p4CaregiverB.earnings.addDialog.title'),
          variant: TypeVariant.lead, weight: AppFontWeight.bold),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Segmented<PayoutAccountType>(
              value: _type,
              onChanged: (v) => setState(() => _type = v),
              options: [
                SegmentOption(PayoutAccountType.bank,
                    t('p4CaregiverB.earnings.addDialog.bank')),
                SegmentOption(PayoutAccountType.mobileWallet,
                    t('p4CaregiverB.earnings.addDialog.wallet')),
              ],
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: isBank
                  ? t('p4CaregiverB.earnings.addDialog.bankName')
                  : t('p4CaregiverB.earnings.addDialog.walletProvider'),
              hint: isBank
                  ? t('p4CaregiverB.earnings.addDialog.bankNameHint')
                  : t('p4CaregiverB.earnings.addDialog.walletProviderHint'),
              controller: _provider,
              textInputAction: TextInputAction.next,
            ),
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
              hint: isBank
                  ? t('p4CaregiverB.earnings.addDialog.bankNumberHint')
                  : t('p4CaregiverB.earnings.addDialog.mobileNumberHint'),
              controller: _number,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              errorText: _error,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: AppText(t('p4CaregiverB.earnings.addDialog.cancel'),
              weight: AppFontWeight.semibold, color: c.textMuted),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: AppText(
              _busy
                  ? t('p4CaregiverB.earnings.addDialog.saving')
                  : t('p4CaregiverB.earnings.addDialog.add'),
              weight: AppFontWeight.bold, color: c.brand(700)),
        ),
      ],
    );
  }
}
