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
                onTap: () => onOpenAddress?.call(addresses[i]),
                onDelete: () => _confirmDeleteAddress(context, ref, t, addresses[i]),
              ),
            ),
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
  final c = context.care;
  final name = (address.label?.trim().isNotEmpty ?? false)
      ? address.label!.trim()
      : (address.addressLine.trim().isEmpty
          ? t('p4CustomerB.addresses.addressFallback')
          : address.addressLine.trim());
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      title: AppText(t('p4Contacts.deleteAddressTitle'),
          variant: TypeVariant.title, weight: AppFontWeight.bold),
      content: AppText(t('p4Contacts.deleteAddressMessage', {'name': name}),
          color: c.textMuted),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: AppText(t('p4Contacts.cancel'),
              weight: AppFontWeight.semibold, color: c.textMuted),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: AppText(t('p4Contacts.remove'),
              weight: AppFontWeight.bold, color: c.feedback('danger700')),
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
            const SizedBox(width: Space.xs),
            IconButton(
              tooltip: t('p4Contacts.deleteTooltip'),
              onPressed: onDelete,
              icon: Icon(LucideIcons.trash2,
                  size: 19, color: c.feedback('danger600')),
            ),
          ],
        ),
      ),
    );
  }
}
