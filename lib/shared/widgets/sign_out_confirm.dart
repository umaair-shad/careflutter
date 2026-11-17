import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/messages_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../features/auth/state/auth_controller.dart';
import 'app_sheet.dart';

/// The same sign-out confirmation for both roles. Centralised so the customer
/// Account tab and the caregiver More tab cannot drift apart.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final t = ref.read(translateProvider);
  final confirmed = await showAppSheet<bool>(
    context: context,
    title: t('common.signOut.title'),
    subtitle: t('common.signOut.confirm'),
    body: (ctx) => const SizedBox(height: Space.sm),
    actions: (ctx) => Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t('common.signOut.cancel')),
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: ctx.care.feedback('danger600'),
            ),
            child: Text(t('common.signOut.confirmAction')),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  if (context.mounted) {
    await ref.read(authControllerProvider.notifier).signOut();
  }
}
