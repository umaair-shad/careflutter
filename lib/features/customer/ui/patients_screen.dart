import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/patient.dart';

String _relationshipLabel(String r) => switch (r) {
      'SELF' => 'You',
      'FAMILY_MEMBER' => 'Family member',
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
class PatientsScreen extends ConsumerWidget {
  const PatientsScreen({super.key, this.onAddPatient, this.onOpenPatient});

  /// Opens the create-patient form.
  final VoidCallback? onAddPatient;

  /// Opens a patient (by id) for editing.
  final ValueChanged<String>? onOpenPatient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final async = ref.watch(customerPatientsProvider);

    return AppScreen(
      title: 'My patients',
      scroll: false,
      trailing: IconButton(
        tooltip: 'Add patient',
        onPressed: onAddPatient, // TODO(route)
        icon: Icon(LucideIcons.userPlus, color: c.brand(700)),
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
            error: e, onRetry: () => ref.invalidate(customerPatientsProvider)),
        data: (patients) {
          if (patients.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.users,
                title: 'No patients yet',
                text: 'Add the people you book care for.',
                action: AppButton(
                  label: 'Add patient',
                  icon: LucideIcons.plus,
                  onPressed: onAddPatient, // TODO(route)
                ),
              ),
            );
          }
          return RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async => ref.invalidate(customerPatientsProvider),
            child: ListView.separated(
              itemCount: patients.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => _PatientCard(
                patient: patients[i],
                onTap: () => onOpenPatient?.call(patients[i].id), // TODO(route)
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PatientCard extends StatelessWidget {
  const _PatientCard({required this.patient, required this.onTap});
  final PatientProfile patient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final name = patient.name.isEmpty ? 'Patient' : patient.name;
    final age = _ageFrom(patient.dateOfBirth);
    final meta = [
      _relationshipLabel(patient.relationship),
      if (age != null) '$age yrs',
    ].join(' · ');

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
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(100),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: AppText(_initials(name),
                  weight: AppFontWeight.bold, color: c.brand(800)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(name, weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(meta,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
