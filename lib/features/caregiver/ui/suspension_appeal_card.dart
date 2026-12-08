import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_error.dart';
import '../data/caregiver_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/toast.dart';

const _appealReasons = [
  'Misunderstanding or false report',
  'Resolved the issue / strike',
  'Account suspended by mistake',
  'Requesting reinstatement review',
];

/// In-app Account Appeal Form shown to suspended caregivers instead of
/// "email or contact support". Appeals flow directly to the Admin Console.
class SuspensionAppealCard extends ConsumerStatefulWidget {
  const SuspensionAppealCard({super.key});

  @override
  ConsumerState<SuspensionAppealCard> createState() =>
      _SuspensionAppealCardState();
}

class _SuspensionAppealCardState extends ConsumerState<SuspensionAppealCard> {
  Map<String, dynamic>? _appeal;
  bool _loading = true;
  bool _submitting = false;
  String _reason = _appealReasons.first;
  final _detailsCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final resp = await ref
          .read(caregiverDioProvider)
          .get<dynamic>('/caregiver/appeals/latest');
      final res = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : const <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _appeal = res['appeal'] is Map
            ? Map<String, dynamic>.from(res['appeal'] as Map)
            : null;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_detailsCtrl.text.trim().isEmpty) {
      AppToast.show(context, 'Please explain why your account should be reinstated.',
          error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final resp = await ref
          .read(caregiverDioProvider)
          .post<dynamic>('/caregiver/appeals', data: {
        'reason': _reason,
        'details': _detailsCtrl.text.trim(),
      });
      final res = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : const <String, dynamic>{};
      if (!mounted) return;
      _detailsCtrl.clear();
      setState(() {
        _appeal = res['appeal'] is Map
            ? Map<String, dynamic>.from(res['appeal'] as Map)
            : null;
      });
      AppToast.show(
          context, 'Appeal submitted! Our Admin team will review it shortly.');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (e) {
      if (mounted) AppToast.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: Space.md),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final status = _appeal?['status']?.toString();

    if (status == 'PENDING') {
      return Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: c.accent(50),
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.accent(300)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.clock, size: 18, color: c.accent(700)),
                const SizedBox(width: 8),
                AppText(
                  'Appeal Under Admin Review',
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  color: c.accent(700),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            AppText(
              'Reason: ${_appeal?['reason'] ?? ''}',
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
            ),
            if ((_appeal?['details']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              AppText(
                _appeal!['details'].toString(),
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
            ],
            const SizedBox(height: Space.sm),
            AppText(
              'Our Admin team has received your appeal and will notify you once decided.',
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.brand(200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppText(
            'Submit an Account Appeal',
            variant: TypeVariant.lead,
            weight: AppFontWeight.extrabold,
          ),
          const SizedBox(height: 4),
          AppText(
            'Submit your appeal directly here for Admin review and account reinstatement.',
            variant: TypeVariant.small,
            color: c.textMuted,
          ),
          if (status == 'REJECTED') ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.feedback('danger50'),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    'Previous appeal declined',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.feedback('danger700'),
                  ),
                  if ((_appeal?['adminNote']?.toString() ?? '').isNotEmpty)
                    AppText(
                      'Admin note: ${_appeal!['adminNote']}',
                      variant: TypeVariant.caption,
                      color: c.feedback('danger700'),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Space.md),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in _appealReasons)
                GestureDetector(
                  onTap: () => setState(() => _reason = r),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _reason == r ? c.brand(800) : c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(
                        color: _reason == r ? c.brand(800) : c.border,
                      ),
                    ),
                    child: AppText(
                      r,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: _reason == r ? Colors.white : c.text,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            controller: _detailsCtrl,
            label: 'Explain your appeal',
            hint: 'Share context or steps taken so Admin can review your account…',
            maxLines: 4,
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: 'Submit Appeal to Admin',
            icon: LucideIcons.send,
            block: true,
            loading: _submitting,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}
