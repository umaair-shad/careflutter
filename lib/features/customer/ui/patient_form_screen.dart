import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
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

  /// Called after a successful save.
  final VoidCallback? onDone;

  @override
  ConsumerState<PatientFormScreen> createState() => _PatientFormScreenState();
}

class _PatientFormScreenState extends ConsumerState<PatientFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _dob;
  late final TextEditingController _gender;
  late final TextEditingController _medical;
  late PatientRelation _relationship;

  String? _nameError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _dob = TextEditingController(text: e?.dateOfBirth ?? '');
    _gender = TextEditingController(text: e?.gender ?? '');
    _medical = TextEditingController(text: e?.medicalContext ?? '');
    _relationship =
        PatientRelation.from(e?.relationship) ?? PatientRelation.self;
  }

  @override
  void dispose() {
    _name.dispose();
    _dob.dispose();
    _gender.dispose();
    _medical.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Name is required.');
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

    final input = PatientInput(
      name: name,
      relationship: _relationship,
      dateOfBirth: opt(_dob),
      gender: opt(_gender),
      medicalContext: opt(_medical),
    );

    final api = ref.read(customerApiProvider);
    try {
      if (widget.existing != null) {
        await api.updatePatient(widget.existing!.id, input);
      } else {
        await api.createPatient(input);
      }
      if (!mounted) return;
      ref.invalidate(customerPatientsProvider);
      AppToast.show(context, 'Patient saved');
      widget.onDone?.call();
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final editing = widget.existing != null;

    return AppScreen(
      title: editing ? 'Edit patient' : 'Add patient',
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Name',
            hint: 'Full name',
            controller: _name,
            textInputAction: TextInputAction.next,
            errorText: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: Space.lg),
          AppText('Relationship',
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.xs),
          Segmented<PatientRelation>(
            value: _relationship,
            onChanged: (v) => setState(() => _relationship = v),
            options: const [
              SegmentOption(PatientRelation.self, 'Self'),
              SegmentOption(PatientRelation.familyMember, 'Family member'),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Date of birth',
            hint: 'YYYY-MM-DD',
            controller: _dob,
            keyboardType: TextInputType.datetime,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Gender',
            hint: 'Optional',
            controller: _gender,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Medical context',
            hint: 'Conditions, allergies, notes (optional)',
            controller: _medical,
            keyboardType: TextInputType.multiline,
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: editing ? 'Save changes' : 'Add patient',
            icon: Icons.check_rounded,
            block: true,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
