import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';

/// The customer's saved addresses. Mirrors RN `AddressesScreen`.
/// Reads [customerAddressesProvider] from the data layer.
class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key, this.onAddAddress, this.onOpenAddress});

  /// Opens the create-address form.
  final VoidCallback? onAddAddress;

  /// Opens an address (by id) for editing.
  final ValueChanged<Address>? onOpenAddress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerAddressesProvider);

    return AppScreen(
      title: t('p4CustomerB.addresses.title'),
      scroll: false,
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 104),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
            error: e, onRetry: () => ref.invalidate(customerAddressesProvider)),
        data: (addresses) {
          if (addresses.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.mapPinOff,
                title: t('p4CustomerB.addresses.emptyTitle'),
                text: t('p4CustomerB.addresses.emptyText'),
                action: AppButton(
                  label: t('p4CustomerB.addresses.add'),
                  icon: LucideIcons.plus,
                  onPressed: onAddAddress,
                ),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: RefreshIndicator(
                  color: c.brand(700),
                  onRefresh: () async {
                    ref.invalidate(customerAddressesProvider);
                    await ref
                        .read(customerAddressesProvider.future)
                        .catchError((_) => addresses);
                  },
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: Space.lg),
                    itemCount: addresses.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Space.sm + 2),
                    itemBuilder: (_, i) => Entrance(
                      delay: Duration(milliseconds: 35 * (i.clamp(0, 8))),
                      child: _AddressCard(
                        address: addresses[i],
                        t: t,
                        onTap: () => onOpenAddress?.call(addresses[i]),
                        onDelete: () => _confirmDeleteAddress(
                            context, ref, t, addresses[i]),
                      ),
                    ),
                  ),
                ),
              ),
              if (onAddAddress != null) ...[
                const SizedBox(height: Space.sm),
                AppButton(
                  label: t('p4CustomerB.addresses.add'),
                  icon: LucideIcons.mapPinPlus,
                  block: true,
                  onPressed: onAddAddress,
                ),
                const SizedBox(height: Space.xs),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Confirms + deletes a saved address, then refreshes the list.
Future<void> _confirmDeleteAddress(
  BuildContext context,
  WidgetRef ref,
  Translate t,
  Address address,
) async {
  final name = (address.label?.trim().isNotEmpty ?? false)
      ? address.label!.trim()
      : (address.addressLine.trim().isEmpty
          ? t('p4CustomerB.addresses.addressFallback')
          : address.addressLine.trim());
  final confirmed = await showAppSheet<bool>(
    context: context,
    title: t('p4Contacts.deleteAddressTitle'),
    subtitle: t('p4Contacts.deleteAddressMessage', {'name': name}),
    body: (_) => const SizedBox.shrink(),
    actions: (sheetCtx) => Row(
      children: [
        Expanded(
          child: AppButton(
            label: t('p4Contacts.cancel'),
            variant: ButtonVariant.secondary,
            onPressed: () => Navigator.of(sheetCtx).pop(false),
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: AppButton(
            label: t('p4Contacts.remove'),
            variant: ButtonVariant.danger,
            icon: LucideIcons.trash2,
            onPressed: () => Navigator.of(sheetCtx).pop(true),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await ref.read(customerApiProvider).removeAddress(address.id);
    if (!context.mounted) return;
    ref.invalidate(customerAddressesProvider);
    AppToast.show(context, t('p4Contacts.addressRemoved'));
  } catch (e) {
    if (context.mounted) {
      AppToast.show(context, _deleteErrorText(e), error: true);
    }
  }
}

String _deleteErrorText(Object e) {
  final dynamic err = e;
  try {
    final msg = err.message;
    if (msg is String && msg.isNotEmpty) return msg;
  } catch (_) {}
  return e.toString();
}

class _AddressCard extends StatelessWidget {
  const _AddressCard(
      {required this.address,
      required this.t,
      required this.onTap,
      required this.onDelete});
  final Address address;
  final Translate t;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  IconData _iconFor(String label) {
    final l = label.toLowerCase();
    if (l.contains('home') || l.contains('house') || l.contains('ghar')) {
      return LucideIcons.home;
    }
    if (l.contains('office') || l.contains('work')) {
      return LucideIcons.building2;
    }
    return LucideIcons.mapPin;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final label = (address.label?.trim().isNotEmpty ?? false)
        ? address.label!.trim()
        : t('p4CustomerB.addresses.addressFallback');
    final lat = double.tryParse(address.latitude.trim());
    final lng = double.tryParse(address.longitude.trim());
    final hasGps = lat != null && lng != null && !(lat == 0 && lng == 0);

    return PressScale(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.22 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.lg),
                  ),
                  alignment: Alignment.center,
                  child: Icon(_iconFor(label), size: 20, color: c.brand(700)),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: AppText(
                              label,
                              variant: TypeVariant.body,
                              weight: AppFontWeight.extrabold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (address.city.isNotEmpty) ...[
                            const SizedBox(width: Space.xs + 2),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: c.brand(50),
                                borderRadius: BorderRadius.circular(Radii.pill),
                              ),
                              child: AppText(
                                address.city,
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.brand(700),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      AppText(
                        address.addressLine,
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (hasGps) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(LucideIcons.navigation,
                                size: 11, color: c.feedback('success600')),
                            const SizedBox(width: 4),
                            AppText(
                              'Location pinned',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.semibold,
                              color: c.feedback('success700'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm + 2),
            Divider(height: 1, color: c.border),
            const SizedBox(height: Space.xs + 2),
            Row(
              children: [
                InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(Radii.md),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.pencil,
                            size: 13, color: c.brand(700)),
                        const SizedBox(width: 5),
                        AppText(
                          'Edit address',
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.brand(700),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(Radii.md),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.trash2,
                            size: 13, color: c.feedback('danger600')),
                        const SizedBox(width: 4),
                        AppText(
                          t('p4Contacts.remove'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.feedback('danger600'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
