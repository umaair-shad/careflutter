import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/customer_enums.dart';
import '../domain/patient.dart';

/// Create or edit a patient. Mirrors RN `PatientFormScreen`.
class PatientFormScreen extends ConsumerStatefulWidget {
  const PatientFormScreen({super.key, this.existing, this.onDone});

  /// When present, the form edits this patient; otherwise it creates one.
  final PatientProfile? existing;

  /// Called after a successful save with the patient id, so the caller can
  /// select the new patient immediately.
  final ValueChanged<String>? onDone;

  @override
  ConsumerState<PatientFormScreen> createState() => _PatientFormScreenState();
}

class _PatientFormScreenState extends ConsumerState<PatientFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _medical;
  late PatientRelation _relationship;
  DateTime? _dob;
  String? _gender;

  String? _nameError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _medical = TextEditingController(text: e?.medicalContext ?? '');
    _relationship =
        PatientRelation.from(e?.relationship) ?? PatientRelation.self;
    final dob = e?.dateOfBirth;
    _dob = (dob == null || dob.isEmpty) ? null : DateTime.tryParse(dob);
    final gender = e?.gender;
    _gender = (gender == null || gender.isEmpty) ? null : gender;
  }

  @override
  void dispose() {
    _name.dispose();
    _medical.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = t('p4CustomerB.patientForm.nameRequired'));
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });

    String? opt(TextEditingController c) {
      final v = c.text.trim();
      return v.isEmpty ? null : v;
    }

    String? dobStr() {
      final d = _dob;
      if (d == null) return null;
      final mm = d.month.toString().padLeft(2, '0');
      final dd = d.day.toString().padLeft(2, '0');
      return '${d.year}-$mm-$dd';
    }

    final input = PatientInput(
      name: name,
      relationship: _relationship,
      dateOfBirth: dobStr(),
      gender: _gender,
      medicalContext: opt(_medical),
    );

    final api = ref.read(customerApiProvider);
    try {
      final String savedId;
      if (widget.existing != null) {
        savedId = widget.existing!.id;
        await api.updatePatient(savedId, input);
      } else {
        final created = await api.createPatient(input);
        savedId = created.id;
      }
      if (!mounted) return;
      ref.invalidate(customerPatientsProvider);
      AppToast.show(context, t('p4CustomerB.patientForm.saved'));
      widget.onDone?.call(savedId);
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Only the name is required — the submit button stays disabled until it is
  /// filled in.
  bool get _canSave => _name.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final editing = widget.existing != null;

    return AppScreen(
      title: editing
          ? t('p4CustomerB.patientForm.editTitle')
          : t('p4CustomerB.patientForm.addTitle'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // One bordered card holds the whole form, so the fields read as a
          // single surface rather than floating controls.
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: t('p4CustomerB.patientForm.nameLabel'),
                  hint: t('p4CustomerB.patientForm.nameHint'),
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  errorText: _nameError,
                  onChanged: (_) => setState(() {
                    if (_nameError != null) _nameError = null;
                  }),
                ),
                const SizedBox(height: Space.md),
                AppText(t('p4CustomerB.patientForm.relationship'),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.textMuted),
                const SizedBox(height: Space.xs),
                Segmented<PatientRelation>(
                  value: _relationship,
                  onChanged: (v) => setState(() => _relationship = v),
                  options: [
                    SegmentOption(PatientRelation.self,
                        t('p4CustomerB.patientForm.relationSelf')),
                    SegmentOption(PatientRelation.familyMember,
                        t('p4CustomerB.patientForm.relationFamily')),
                  ],
                ),
                const SizedBox(height: Space.md),
                AppDateField(
                  label: t('p4CustomerB.patientForm.dobLabel'),
                  value: _dob,
                  placeholder: t('p4CustomerB.patientForm.dobPlaceholder'),
                  lastDate: DateTime.now(),
                  onChanged: (d) => setState(() => _dob = d),
                ),
                const SizedBox(height: Space.md),
                AppSelectField<String>(
                  label: t('p4CustomerB.patientForm.genderLabel'),
                  value: _gender,
                  placeholder: t('p4CustomerB.patientForm.genderPlaceholder'),
                  title: t('p4CustomerB.patientForm.genderLabel'),
                  options: [
                    (
                      value: 'MALE',
                      label: t('p4CustomerB.patientForm.genderMale')
                    ),
                    (
                      value: 'FEMALE',
                      label: t('p4CustomerB.patientForm.genderFemale')
                    ),
                    (
                      value: 'OTHER',
                      label: t('p4CustomerB.patientForm.genderOther')
                    ),
                  ],
                  onChanged: (v) => setState(() => _gender = v),
                ),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: t('p4CustomerB.patientForm.medicalLabel'),
                  hint: t('p4CustomerB.patientForm.medicalHint'),
                  controller: _medical,
                  keyboardType: TextInputType.multiline,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: editing
                ? t('p4CustomerB.patientForm.saveChanges')
                : t('p4CustomerB.patientForm.addTitle'),
            icon: LucideIcons.check,
            block: true,
            loading: _saving,
            onPressed: (_saving || !_canSave) ? null : _save,
          ),
        ],
      ),
    );
  }
}
