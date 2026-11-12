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
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';

/// The customer's saved addresses. Mirrors RN `AddressesScreen`.
/// Reads [customerAddressesProvider] from the data layer.
class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key, this.onAddAddress, this.onOpenAddress});

  /// Opens the create-address form.
  final VoidCallback? onAddAddress;

  /// Opens an address (by id) for editing.
  final ValueChanged<String>? onOpenAddress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerAddressesProvider);

    return AppScreen(
      title: t('p4CustomerB.addresses.title'),
      scroll: false,
      trailing: IconButton(
        tooltip: t('p4CustomerB.addresses.addTooltip'),
        onPressed: onAddAddress, // TODO(route)
        icon: Icon(LucideIcons.mapPinPlus, color: c.brand(700)),
      ),
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 84),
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
                  onPressed: onAddAddress, // TODO(route)
                ),
              ),
            );
          }
          return RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async => ref.invalidate(customerAddressesProvider),
            child: ListView.separated(
              itemCount: addresses.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => _AddressCard(
                address: addresses[i],
                t: t,
                onTap: () => onOpenAddress?.call(addresses[i].id), // TODO(route)
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.address, required this.t, required this.onTap});
  final Address address;
  final Translate t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final label = (address.label?.trim().isNotEmpty ?? false)
        ? address.label!.trim()
        : t('p4CustomerB.addresses.addressFallback');

    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(LucideIcons.mapPin,
                  color: c.brand(700), size: 22),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(label, weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(address.addressLine,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 2),
                  if (address.city.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    AppText(address.city,
                        variant: TypeVariant.small,
                        weight: AppFontWeight.semibold,
                        color: c.brand(700),
                        maxLines: 1),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Icon(LucideIcons.chevronRight, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
