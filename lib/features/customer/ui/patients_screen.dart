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
class PatientsScreen extends ConsumerWidget {
  const PatientsScreen({super.key, this.onAddPatient, this.onOpenPatient});

  /// Opens the create-patient form.
  final VoidCallback? onAddPatient;

  /// Opens a patient (by id) for editing.
  final ValueChanged<PatientProfile>? onOpenPatient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerPatientsProvider);

    return AppScreen(
      title: t('p4CustomerB.patients.title'),
      scroll: false,
      trailing: IconButton(
        tooltip: t('p4CustomerB.patients.addTooltip'),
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
                title: t('p4CustomerB.patients.emptyTitle'),
                text: t('p4CustomerB.patients.emptyText'),
                action: AppButton(
                  label: t('p4CustomerB.patients.add'),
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
                t: t,
                onTap: () => onOpenPatient?.call(patients[i]),
                onDelete: () => _confirmDeletePatient(context, ref, t, patients[i]),
              ),
            ),
          );
        },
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
  final c = context.care;
  final name = patient.name.trim().isEmpty
      ? t('p4CustomerB.patients.patientFallback')
      : patient.name.trim();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      title: AppText(t('p4Contacts.deletePatientTitle'),
          variant: TypeVariant.title, weight: AppFontWeight.bold),
      content: AppText(t('p4Contacts.deletePatientMessage', {'name': name}),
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
