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
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/patient.dart';

String _relationshipLabel(Translate t, String r) => switch (r) {
      'SELF' => t('p4CustomerB.patients.relationSelf'),
      'FAMILY_MEMBER' => t('p4CustomerB.patients.relationFamily'),
      _ => r,
    };

/// Friendly age label from a `YYYY-MM-DD` date of birth (hides `0 years`).
String? _ageLabel(Translate t, String? dob) {
  if (dob == null || dob.isEmpty) return null;
  final d = DateTime.tryParse(dob);
  if (d == null) return null;
  final now = DateTime.now();
  if (d.isAfter(now)) return null;
  var years = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) {
    years--;
  }
  if (years >= 1) return t('p4CustomerB.patients.years', {'n': years});
  final months =
      (now.year - d.year) * 12 + now.month - d.month - (now.day < d.day ? 1 : 0);
  if (months >= 1) return '$months mos';
  final days = now.difference(d).inDays;
  if (days >= 1) return '< 1 mo';
  return null;
}

/// The customer's managed patients. Mirrors RN `PatientsScreen`.
class PatientsScreen extends ConsumerStatefulWidget {
  const PatientsScreen({super.key, this.onAddPatient, this.onOpenPatient});

  /// Opens the create-patient form.
  final VoidCallback? onAddPatient;

  /// Opens a patient (by id) for editing.
  final ValueChanged<PatientProfile>? onOpenPatient;

  @override
  ConsumerState<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends ConsumerState<PatientsScreen> {
  final _searchCtrl = TextEditingController();
  String? _relationship;
  String _query = '';
  String _sort = 'name';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final res = await showAppListingFilterSheet<String, String>(
      context: context,
      title: 'Filter Patients',
      showSearch: false,
      statusLabel: 'Relationship',
      statusOptions: const [
        FilterOption('SELF', 'Self'),
        FilterOption('FAMILY_MEMBER', 'Family Member'),
      ],
      initialStatus: _relationship,
      sortLabel: 'Sort by',
      sortOptions: const [
        FilterOption('name', 'Name (A-Z)'),
        FilterOption('newest', 'Newest first'),
        FilterOption('oldest', 'Oldest first'),
      ],
      initialSort: _sort,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.reset) {
          _relationship = null;
          _sort = 'name';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _relationship = res.status;
        _sort = res.sort ?? 'name';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerPatientsProvider);
    final hasActiveFilters =
        _relationship != null || _query.isNotEmpty || _sort != 'name';

    return AppScreen(
      title: t('p4CustomerB.patients.title'),
      scroll: false,
      trailing: IconButton(
        tooltip: 'Filter',
        onPressed: _openFilters,
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color: hasActiveFilters ? c.brand(700) : c.text,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _searchCtrl,
            hint: t('common.search.patients'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.sm),
          async.maybeWhen(
            data: (patients) {
              if (patients.isEmpty) return const SizedBox.shrink();
              final selfCount =
                  patients.where((p) => p.relationship == 'SELF').length;
              final famCount = patients.length - selfCount;
              return Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (rel, label, count) in [
                        (null, 'All', patients.length),
                        ('SELF', t('p4CustomerB.patients.relationSelf'), selfCount),
                        ('FAMILY_MEMBER', t('p4CustomerB.patients.relationFamily'), famCount),
                      ]) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: Space.xs + 2),
                          child: PressScale(
                            onTap: () => setState(() => _relationship = rel),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: _relationship == rel
                                    ? c.brand(700)
                                    : c.surface,
                                borderRadius:
                                    BorderRadius.circular(Radii.pill),
                                border: Border.all(
                                  color: _relationship == rel
                                      ? c.brand(700)
                                      : c.border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppText(
                                    label,
                                    variant: TypeVariant.caption,
                                    weight: AppFontWeight.bold,
                                    color: _relationship == rel
                                        ? Colors.white
                                        : c.text,
                                  ),
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: _relationship == rel
                                          ? Colors.white.withValues(alpha: 0.22)
                                          : c.surfaceMuted,
                                      borderRadius:
                                          BorderRadius.circular(Radii.pill),
                                    ),
                                    child: AppText(
                                      '$count',
                                      variant: TypeVariant.caption,
                                      weight: AppFontWeight.bold,
                                      color: _relationship == rel
                                          ? Colors.white
                                          : c.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
            orElse: () => const SizedBox(height: Space.sm),
          ),
          Expanded(
            child: async.when(
              loading: () => ListView(
                children: List.generate(
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: Space.md),
                    child: Skeleton(height: 100),
                  ),
                ),
              ),
              error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(customerPatientsProvider)),
              data: (patients) {
                if (patients.isEmpty) {
                  return Center(
                    child: EmptyView(
                      icon: LucideIcons.users,
                      title: t('p4CustomerB.patients.emptyTitle'),
                      text: t('p4CustomerB.patients.emptyText'),
                      action: AppButton(
                        label: t('p4CustomerB.patients.add'),
                        icon: LucideIcons.plus,
                        onPressed: widget.onAddPatient,
                      ),
                    ),
                  );
                }
                final q = _query.trim().toLowerCase();
                final filtered = patients.where((p) {
                  final relOk =
                      _relationship == null || p.relationship == _relationship;
                  final qOk = q.isEmpty || p.name.toLowerCase().contains(q);
                  return relOk && qOk;
                }).toList();
                if (_sort == 'newest') {
                  filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
                } else if (_sort == 'oldest') {
                  filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
                } else {
                  filtered.sort((a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                }

                if (filtered.isEmpty) {
                  return const Center(
                    child: EmptyView(
                      icon: LucideIcons.searchX,
                      title: 'No matching patients',
                      text: 'Try adjusting your filters.',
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
                          ref.invalidate(customerPatientsProvider);
                          await ref
                              .read(customerPatientsProvider.future)
                              .catchError((_) => patients);
                        },
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: Space.lg),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: Space.sm + 2),
                          itemBuilder: (_, i) => Entrance(
                            delay: Duration(milliseconds: 35 * (i.clamp(0, 8))),
                            child: _PatientCard(
                              patient: filtered[i],
                              t: t,
                              onTap: () =>
                                  widget.onOpenPatient?.call(filtered[i]),
                              onDelete: () => _confirmDeletePatient(
                                  context, ref, t, filtered[i]),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.onAddPatient != null) ...[
                      const SizedBox(height: Space.sm),
                      AppButton(
                        label: t('p4CustomerB.patients.add'),
                        icon: LucideIcons.userPlus,
                        block: true,
                        onPressed: widget.onAddPatient,
                      ),
                      const SizedBox(height: Space.xs),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Confirms + deletes a patient, then refreshes the list. The backend refuses
/// deletion once the patient has bookings — that message surfaces via toast.
Future<void> _confirmDeletePatient(
  BuildContext context,
  WidgetRef ref,
  Translate t,
  PatientProfile patient,
) async {
  final name = patient.name.trim().isEmpty
      ? t('p4CustomerB.patients.patientFallback')
      : patient.name.trim();
  // A bottom sheet rather than a centred alert: it rises from the thumb zone
  // and keeps the list visible behind it.
  final confirmed = await showAppSheet<bool>(
    context: context,
    title: t('p4Contacts.deletePatientTitle'),
    subtitle: t('p4Contacts.deletePatientMessage', {'name': name}),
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
    await ref.read(customerApiProvider).removePatient(patient.id);
    if (!context.mounted) return;
    ref.invalidate(customerPatientsProvider);
    AppToast.show(context, t('p4Contacts.patientRemoved'));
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

class _PatientCard extends StatelessWidget {
  const _PatientCard(
      {required this.patient,
      required this.t,
      required this.onTap,
      required this.onDelete});
  final PatientProfile patient;
  final Translate t;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final name = patient.name.isEmpty
        ? t('p4CustomerB.patients.patientFallback')
        : patient.name;
    final ageText = _ageLabel(t, patient.dateOfBirth);
    final isSelf = patient.relationship == 'SELF';
    final gender = (patient.gender ?? '').trim();
    final hasNotes = (patient.medicalContext ?? '').trim().isNotEmpty;
    final subParts = [
      ?ageText,
      if (gender.isNotEmpty)
        gender[0].toUpperCase() + gender.substring(1).toLowerCase(),
      if (hasNotes) 'Medical notes added',
    ];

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
              children: [
                Avatar(name: name, size: 46, colorful: true),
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
                              name,
                              variant: TypeVariant.body,
                              weight: AppFontWeight.extrabold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: Space.xs + 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: isSelf
                                  ? c.brand(50)
                                  : c.feedback('info50'),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: AppText(
                              _relationshipLabel(t, patient.relationship),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: isSelf
                                  ? c.brand(700)
                                  : c.feedback('info700'),
                            ),
                          ),
                        ],
                      ),
                      if (subParts.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        AppText(
                          subParts.join(' · '),
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                          'Edit profile',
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
