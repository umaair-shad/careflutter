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
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import '../data/teleconsult_api.dart';
import '../domain/teleconsult_models.dart';

/// Dedicated Doctor Teleconsultations listing page with Search + Status
/// Filters and a quick shortcut to Teleconsultation Settings.
class DoctorTeleconsultsScreen extends ConsumerStatefulWidget {
  const DoctorTeleconsultsScreen({super.key});

  @override
  ConsumerState<DoctorTeleconsultsScreen> createState() =>
      _DoctorTeleconsultsScreenState();
}

class _DoctorTeleconsultsScreenState
    extends ConsumerState<DoctorTeleconsultsScreen> {
  List<TeleconsultDetail> _items = const [];
  bool _loading = true;
  String? _error;
  bool _busyAction = false;

  final _searchCtrl = TextEditingController();
  String _query = '';
  String _statusFilter = 'ALL';

  static const _statusOptions = <(String wire, String label)>[
    ('ALL', 'All'),
    ('REQUESTED', 'Requested'),
    ('CONFIRMED', 'Confirmed'),
    ('IN_CALL', 'In Call'),
    ('AWAITING_NOTES', 'Awaiting Notes'),
    ('COMPLETED', 'Completed'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await ref
          .read(caregiverTeleconsultApiProvider)
          .list(limit: 50);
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

  Future<void> _accept(String id) async {
    setState(() => _busyAction = true);
    try {
      await ref.read(caregiverTeleconsultApiProvider).accept(id);
      if (!mounted) return;
      AppToast.show(context, 'Teleconsultation accepted.');
      await _load(silent: true);
      if (mounted) context.push('/caregiver/teleconsultation/$id');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _decline(String id) async {
    setState(() => _busyAction = true);
    try {
      await ref
          .read(caregiverTeleconsultApiProvider)
          .decline(id, reason: 'Unavailable');
      if (!mounted) return;
      AppToast.show(context, 'Teleconsultation declined.');
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final q = _query.trim().toLowerCase();
    final filtered = _items.where((tc) {
      final statusOk = _statusFilter == 'ALL' || tc.status == _statusFilter;
      final qOk = q.isEmpty ||
          tc.patientName.toLowerCase().contains(q) ||
          tc.chiefComplaint.toLowerCase().contains(q) ||
          tc.mode.toLowerCase().contains(q);
      return statusOk && qOk;
    }).toList(growable: false);

    return AppScreen(
      title: 'Teleconsultations',
      showBack: true,
      trailing: IconButton(
        tooltip: 'Teleconsultation Settings',
        icon: Icon(LucideIcons.settings, color: c.text),
        onPressed: () =>
            context.push('/caregiver/teleconsultations/settings'),
      ),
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
                    AppSearchField(
                      controller: _searchCtrl,
                      hint: 'Search patient or symptoms...',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: Space.sm),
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
                                  ? 'No teleconsultation requests yet.'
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
                                          tc.patientName,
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
                                    '${tc.mode} · PKR ${(tc.rateSnapshot / 100).round()} · ${tc.chiefComplaint}',
                                    variant: TypeVariant.caption,
                                    color: c.textMuted,
                                  ),
                                  const SizedBox(height: Space.sm),
                                  if (tc.status == 'REQUESTED')
                                    Row(
                                      children: [
                                        Expanded(
                                          child: AppButton(
                                            label: 'Decline',
                                            variant: ButtonVariant.ghost,
                                            loading: _busyAction,
                                            onPressed: _busyAction
                                                ? null
                                                : () => _decline(tc.id),
                                          ),
                                        ),
                                        const SizedBox(width: Space.sm),
                                        Expanded(
                                          child: AppButton(
                                            label: 'Accept',
                                            loading: _busyAction,
                                            onPressed: _busyAction
                                                ? null
                                                : () => _accept(tc.id),
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    AppButton(
                                      label: 'Open Teleconsultation',
                                      icon: LucideIcons.video,
                                      variant: ButtonVariant.secondary,
                                      block: true,
                                      onPressed: () => context.push(
                                        '/caregiver/teleconsultation/${tc.id}',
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
