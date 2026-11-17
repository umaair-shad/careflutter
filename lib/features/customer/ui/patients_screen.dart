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
import '../../../shared/widgets/app_text_field.dart';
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

/// Years since a `YYYY-MM-DD` date of birth, or null if unparseable.
int? _ageFrom(String? dob) {
  if (dob == null || dob.isEmpty) return null;
  final d = DateTime.tryParse(dob);
  if (d == null) return null;
  final now = DateTime.now();
  var age = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) age--;
  return age < 0 ? null : age;
}

String _initials(String name) {
  final t = name.trim();
  if (t.isEmpty) return '?';
  return t
      .split(RegExp(r'\s+'))
      .take(2)
      .map((w) => w.isEmpty ? '' : w[0])
      .join()
      .toUpperCase();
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
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Filter',
            onPressed: _openFilters,
            icon: Icon(
              LucideIcons.slidersHorizontal,
              color: hasActiveFilters ? c.brand(700) : c.text,
            ),
          ),
          IconButton(
            tooltip: t('p4CustomerB.patients.addTooltip'),
            onPressed: widget.onAddPatient,
            icon: Icon(LucideIcons.userPlus, color: c.brand(700)),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _searchCtrl,
            hint: 'Search patient name...',
            prefix: const Icon(LucideIcons.search, size: 20),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.md),
          Expanded(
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
            error: e, onRetry: () => ref.invalidate(customerPatientsProvider)),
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

          return RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async => ref.invalidate(customerPatientsProvider),
            child: ListView.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => Entrance(
                delay: Duration(milliseconds: 40 * (i.clamp(0, 8))),
                child: _PatientCard(
                  patient: filtered[i],
                  t: t,
                  onTap: () => widget.onOpenPatient?.call(filtered[i]),
                  onDelete: () =>
                      _confirmDeletePatient(context, ref, t, filtered[i]),
                ),
              ),
            ),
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
    final age = _ageFrom(patient.dateOfBirth);
    final meta = [
      _relationshipLabel(t, patient.relationship),
      if (age != null) t('p4CustomerB.patients.years', {'n': age}),
    ].join(' · ');

    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg + 2),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            // Mint avatar circle: where this list gets its warmth.
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child: AppText(_initials(name),
                  weight: AppFontWeight.extrabold, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(name,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.bold,
                      maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(meta,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            IconButton(
              tooltip: t('p4Contacts.deleteTooltip'),
              onPressed: onDelete,
              icon: Icon(LucideIcons.trash2,
                  size: 19, color: c.feedback('danger600')),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
