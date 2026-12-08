import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../data/teleconsult_api.dart';
import '../domain/teleconsult_models.dart';

/// Customer-facing Teleconsultations list — what the home "Teleconsultation"
/// button opens. Read-only: tap a row to open the teleconsultation detail.
class CustomerTeleconsultsScreen extends ConsumerStatefulWidget {
  const CustomerTeleconsultsScreen({super.key});

  @override
  ConsumerState<CustomerTeleconsultsScreen> createState() =>
      _CustomerTeleconsultsScreenState();
}

class _CustomerTeleconsultsScreenState
    extends ConsumerState<CustomerTeleconsultsScreen> {
  List<TeleconsultDetail> _items = const [];
  bool _loading = true;
  String? _error;
  String _statusFilter = 'ALL';

  static const _statusOptions = <(String, String)>[
    ('ALL', 'All'),
    ('REQUESTED', 'Requested'),
    ('CONFIRMED', 'Confirmed'),
    ('IN_CALL', 'In Call'),
    ('COMPLETED', 'Completed'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list =
          await ref.read(customerTeleconsultApiProvider).list(limit: 50);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final filtered = _items
        .where((tc) =>
            _statusFilter == 'ALL' || tc.status == _statusFilter)
        .toList(growable: false);

    return AppScreen(
      title: 'Teleconsultations',
      showBack: true,
      onRefresh: () => _load(silent: true),
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(Space.xl),
                child: CircularProgressIndicator(),
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(_error!,
                            align: TextAlign.center, color: c.textMuted),
                        const SizedBox(height: Space.md),
                        AppButton(label: 'Retry', onPressed: _load),
                      ],
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final opt in _statusOptions) ...[
                            ChoiceChip(
                              label: Text(opt.$2),
                              selected: _statusFilter == opt.$1,
                              onSelected: (_) =>
                                  setState(() => _statusFilter = opt.$1),
                            ),
                            const SizedBox(width: Space.xs),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    if (filtered.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(Space.xl),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(Radii.card),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          children: [
                            Icon(LucideIcons.video,
                                size: 32, color: c.textMuted),
                            const SizedBox(height: Space.sm),
                            AppText(
                              _items.isEmpty
                                  ? 'No teleconsultations yet.'
                                  : 'No teleconsultations match your filter.',
                              variant: TypeVariant.small,
                              color: c.textMuted,
                              align: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else
                      ...filtered.map((tc) => Padding(
                            padding: const EdgeInsets.only(bottom: Space.md),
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
                                    children: [
                                      Expanded(
                                        child: AppText(
                                          tc.formattedDoctorName,
                                          variant: TypeVariant.body,
                                          weight: AppFontWeight.bold,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: Space.sm, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: c.brand(50),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: AppText(
                                          tc.status.replaceAll('_', ' '),
                                          variant: TypeVariant.caption,
                                          weight: AppFontWeight.bold,
                                          color: c.brand(700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  AppText(
                                    'PKR ${(tc.rateSnapshot / 100).round()}'
                                    '${tc.chiefComplaint.isEmpty ? '' : ' · ${tc.chiefComplaint}'}',
                                    variant: TypeVariant.caption,
                                    color: c.textMuted,
                                  ),
                                  const SizedBox(height: Space.sm),
                                  AppButton(
                                    label: 'Open Consultation',
                                    icon: LucideIcons.video,
                                    variant: ButtonVariant.secondary,
                                    block: true,
                                    onPressed: () => context.push(
                                      '/customer/teleconsultation/${tc.id}',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )),
                    const SizedBox(height: Space.xxl),
                  ],
                ),
    );
  }
}
